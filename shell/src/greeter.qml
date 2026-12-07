//@ pragma Env QT_WAYLAND_DISABLE_WINDOWDECORATION=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma AppId archelon.greeter

// Archelon's login screen. greetd starts it through archelon-greeter, inside a bare
// Hyprland (Greeter/hyprland.lua), as the greeter user. It looks like the lock screen
// (Modules/ArchelonLock/ArchelonLockView.qml draws both), talks to greetd for the
// password, and starts your session with hypr-session.
//
// What it knows about you comes from files anyone may read: /etc/passwd for who can log
// in, and /var/lib/archelon/greeter/<user>/ for your wallpaper, colour and picture (your
// shell keeps those up to date: Modules/ArchelonLock/GreeterLook.qml). The last person to
// log in is remembered in /var/cache/archelon-greeter/last-user.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Greetd
import "Modules/ArchelonLock"

ShellRoot {
    id: root

    readonly property string session: "/usr/local/bin/hypr-session"
    readonly property string lookDir: Quickshell.env("ARCHELON_GREETER_LOOK_DIR") || "/var/lib/archelon/greeter"
    readonly property string lastUserFile: "/var/cache/archelon-greeter/last-user"
    readonly property string defaultWallpaper: "/usr/share/backgrounds/archelon/archelon-ocean.png"
    readonly property color defaultAccent: "#2e98e6"

    // ---- who can log in -------------------------------------------------------------------
    property var users: []          // [{name, full}]
    property int current: 0
    readonly property var user: users.length ? users[Math.min(current, users.length - 1)] : null
    readonly property string userName: user ? user.name : ""

    function parseUsers(text) {
        const out = [];
        for (const line of text.split("\n")) {
            const f = line.split(":");
            if (f.length < 7)
                continue;
            const uid = parseInt(f[2]);
            if (!(uid >= 1000 && uid < 60000))
                continue;
            if (/(nologin|false)$/.test(f[6]))
                continue;
            out.push({ name: f[0], full: (f[4] || "").split(",")[0] || f[0], uid: uid });
        }
        out.sort((a, b) => a.uid - b.uid);
        return out;
    }

    function pickRemembered() {
        const last = lastUser.text().trim();
        const i = users.findIndex(u => u.name === last);
        current = i >= 0 ? i : 0;
    }

    FileView {
        id: passwd
        path: Quickshell.env("ARCHELON_GREETER_PASSWD") || "/etc/passwd"
        blockLoading: true
        printErrors: false
        onLoaded: {
            root.users = root.parseUsers(text());
            root.pickRemembered();
        }
    }

    FileView {
        id: lastUser
        path: root.lastUserFile
        blockLoading: true
        printErrors: false
        onLoaded: root.pickRemembered()
    }

    // ---- how it looks: the person's own wallpaper, colour and picture, when known --------
    property var look: ({})

    FileView {
        id: lookFile
        path: root.userName ? `${root.lookDir}/${root.userName}/look.json` : ""
        printErrors: false
        onLoaded: {
            try {
                root.look = JSON.parse(text());
            } catch (e) {
                root.look = {};
            }
        }
        onLoadFailed: root.look = {}
        onPathChanged: root.look = {}
    }

    function lookFileUrl(name) {
        return root.userName && root.look[name] ? `file://${root.lookDir}/${root.userName}/${name}?${root.look.stamp || 0}` : "";
    }

    readonly property color accent: /^#[0-9a-fA-F]{6}$/.test(look.accent || "") ? look.accent : defaultAccent
    readonly property color backdrop: /^#[0-9a-fA-F]{6}$/.test(look.backdrop || "") ? look.backdrop : "#0b0b0c"
    readonly property string wallpaper: look.backdrop ? "" : (lookFileUrl("wallpaper") || "file://" + defaultWallpaper)
    readonly property string avatar: lookFileUrl("avatar")

    // ---- the clock --------------------------------------------------------------------------
    property date now: new Date()
    readonly property bool twelveHour: /a/i.test(Qt.locale().timeFormat(Locale.ShortFormat))

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    // ---- the password, and greetd -----------------------------------------------------------
    property string typed: ""
    property string sent: ""          // the password, held between Enter and greetd's question
    property bool busy: false
    property bool launching: false
    property bool failed: false
    property string message: ""
    property bool messageIsHint: false
    property string prompt: ""        // a second question PAM asked (a new password, a code)
    property bool promptEcho: false

    signal shakeRequested

    function submit() {
        if (busy || launching || !userName)
            return;
        if (prompt !== "") {
            // Answering a follow-up question from PAM.
            busy = true;
            const answer = typed;
            typed = "";
            Greetd.respond(answer);
            return;
        }
        if (typed === "")
            return;
        sent = typed;
        typed = "";
        busy = true;
        failed = false;
        message = "";
        if (Greetd.state !== GreetdState.Inactive)
            Greetd.cancelSession();
        Greetd.createSession(userName);
    }

    // greetd not answering (it should within a second or two): say so, and after a second
    // time give up on this screen so archelon-greeter starts the text login.
    property int stalls: 0
    Timer {
        id: stallTimer
        interval: 20000
        running: root.busy && !root.launching
        onTriggered: {
            root.stalls++;
            if (root.stalls >= 2)
                root.leave();
            else
                root.fail("The login service didn't answer. Try again.");
        }
    }

    // Quit, so archelon-greeter falls back to the text login (after the engine is up:
    // an exit straight from onCompleted is dropped).
    function leave() {
        Qt.callLater(() => Qt.exit(1));
    }

    Component.onCompleted: {
        // Not started by greetd: nothing to log in to (a test run sets ARCHELON_GREETER_TEST).
        if (!Greetd.available && Quickshell.env("ARCHELON_GREETER_TEST") !== "1")
            root.leave();
    }

    function fail(text) {
        sent = "";
        typed = "";
        busy = false;
        prompt = "";
        failed = true;
        message = text;
        messageIsHint = false;
        shakeRequested();
        if (Greetd.state !== GreetdState.Inactive)
            Greetd.cancelSession();
        resetFailed.restart();
    }

    Timer {
        id: resetFailed
        interval: 4000
        onTriggered: {
            root.failed = false;
            root.message = "";
        }
    }

    function switchUser(step) {
        if (users.length < 2 || busy || launching)
            return;
        if (Greetd.state !== GreetdState.Inactive)
            Greetd.cancelSession();
        typed = "";
        prompt = "";
        failed = false;
        message = "";
        current = (current + step + users.length) % users.length;
    }

    Connections {
        target: Greetd

        function onAuthMessage(text, error, responseRequired, echoResponse) {
            if (!responseRequired) {
                // Information from PAM ("Your password will expire in 3 days").
                root.message = text;
                root.messageIsHint = !error;
                return;
            }
            if (root.sent !== "" && !echoResponse) {
                // The password question: answer with what was typed before Enter.
                const answer = root.sent;
                root.sent = "";
                Greetd.respond(answer);
                return;
            }
            // Anything else PAM asks is put to you.
            root.busy = false;
            root.prompt = text.replace(/:\s*$/, "");
            root.promptEcho = echoResponse;
        }

        function onAuthFailure(text) {
            root.fail("Wrong password. Try again.");
        }

        function onError(text) {
            root.fail(text || "Couldn't log in.");
        }

        function onReadyToLaunch() {
            root.sent = "";
            root.prompt = "";
            root.launching = true;
            rememberUser.setText(root.userName + "\n");
            launched.setText("1\n");
            fadeOut.start();
        }
    }

    FileView {
        id: rememberUser
        path: root.lastUserFile
        printErrors: false
    }

    // Tells archelon-greeter that a session was started (so it doesn't fall back).
    FileView {
        id: launched
        path: Quickshell.env("ARCHELON_GREETER_MARK") || ""
        printErrors: false
    }

    // A short fade to black, then the session.
    property real fade: 0
    NumberAnimation {
        id: fadeOut
        target: root
        property: "fade"
        to: 1
        duration: 260
        easing.type: Easing.OutCubic
        onFinished: Greetd.launch([root.session], [], true)
    }

    // ---- power ----------------------------------------------------------------------------
    property string armedAction: ""
    readonly property var powerActions: [
        { id: "suspend", icon: "bedtime", label: "Sleep" },
        { id: "reboot", icon: "restart_alt", label: "Restart" },
        { id: "poweroff", icon: "power_settings_new", label: "Shut down" }
    ]

    function power(id) {
        if (id !== "suspend" && armedAction !== id) {
            armedAction = id;
            disarm.restart();
            return;
        }
        armedAction = "";
        Quickshell.execDetached(["systemctl", id]);
    }

    Timer {
        id: disarm
        interval: 4000
        onTriggered: root.armedAction = ""
    }

    // ---- keys -----------------------------------------------------------------------------
    function handleKey(event) {
        event.accepted = true;
        armedAction = "";
        if (launching)
            return;
        const ctrl = event.modifiers & Qt.ControlModifier;
        // Ctrl + Alt + Backspace: leave this screen for the text login.
        if (ctrl && (event.modifiers & Qt.AltModifier) && event.key === Qt.Key_Backspace) {
            root.leave();
            return;
        }
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            submit();
            return;
        }
        if (busy)
            return;
        if (event.key === Qt.Key_Escape) {
            typed = "";
            if (prompt !== "")
                fail("Login cancelled.");
            return;
        }
        if (event.key === Qt.Key_Up || event.key === Qt.Key_Down || (event.key === Qt.Key_Tab && !typed)) {
            switchUser(event.key === Qt.Key_Up ? -1 : 1);
            return;
        }
        if (event.key === Qt.Key_Backspace) {
            typed = ctrl ? "" : typed.slice(0, -1);
            return;
        }
        if (ctrl && event.key === Qt.Key_U) {
            typed = "";
            return;
        }
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            return;
        if (event.text && event.text.length && event.text.charCodeAt(0) >= 32) {
            typed += event.text;
            failed = false;
        }
    }

    // ---- one window per screen; the password is shared ---------------------------------------
    FontLoader {
        id: iconFont
        source: Qt.resolvedUrl("DCommon/assets/fonts/material-design-icons/variablefont/MaterialSymbolsRounded[FILL,GRAD,opsz,wght].ttf")
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win

            required property var modelData

            screen: modelData
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusiveZone: -1
            WlrLayershell.namespace: "archelon:greeter"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: root.backdrop

            FocusScope {
                anchors.fill: parent
                focus: true
                Keys.onPressed: event => root.handleKey(event)

                ArchelonLockView {
                    id: view
                    anchors.fill: parent

                    accent: root.accent
                    font: "Inter"
                    mono: "JetBrainsMono Nerd Font"
                    clockFont: "JetBrainsMono Nerd Font"
                    iconFont: iconFont.name || "Material Symbols Rounded"
                    radius: 6
                    wallpaper: root.wallpaper
                    backdrop: root.backdrop

                    timeText: Qt.formatTime(root.now, root.twelveHour ? "h:mm" : "HH:mm")
                    ampmText: root.twelveHour ? Qt.formatTime(root.now, "AP") : ""
                    dateText: Qt.formatDate(root.now, "dddd d MMMM")

                    userName: root.user ? root.user.full : ""
                    avatar: root.avatar

                    typedLength: root.promptEcho && root.prompt !== "" ? 0 : root.typed.length
                    placeholder: root.launching ? "Starting…" : root.busy ? "Checking…" : root.prompt !== "" ? (root.promptEcho && root.typed ? root.typed : root.prompt) : "Password"
                    busy: root.busy
                    unlocking: root.launching
                    failed: root.failed
                    message: root.message
                    messageIsHint: root.messageIsHint
                    fieldFocused: true

                    powerActions: root.powerActions
                    armedAction: root.armedAction

                    onPowerClicked: id => root.power(id)
                    onSurfaceClicked: root.armedAction = ""

                    Connections {
                        target: root
                        function onShakeRequested() {
                            view.shake();
                        }
                    }
                }

                // More than one person: the others, along the top. Click one (or press
                // Up, Down or Tab) to log in as them.
                Row {
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.topMargin: Math.round(24 * view.unit)
                    spacing: Math.round(8 * view.unit)
                    visible: root.users.length > 1 && !root.launching

                    Repeater {
                        model: root.users

                        Rectangle {
                            id: chip
                            required property var modelData
                            required property int index
                            readonly property bool chosen: index === root.current

                            height: Math.round(32 * view.unit)
                            width: chipText.implicitWidth + Math.round(28 * view.unit)
                            radius: height / 2
                            color: chosen ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.28) : (chipArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.06, 0.05, 0.06, 0.55))
                            border.width: 1
                            border.color: chosen ? root.accent : Qt.rgba(1, 1, 1, 0.18)

                            Text {
                                id: chipText
                                anchors.centerIn: parent
                                text: chip.modelData.full
                                color: "#f4ecec"
                                font.family: "Inter"
                                font.pixelSize: Math.round(14 * view.unit)
                            }

                            MouseArea {
                                id: chipArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.switchUser(chip.index - root.current)
                            }
                        }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: "black"
                    opacity: root.fade
                    visible: opacity > 0
                }
            }
        }
    }
}
