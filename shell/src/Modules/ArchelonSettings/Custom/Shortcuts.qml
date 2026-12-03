// Keyboard & Mouse › Shortcuts: every Hyprland shortcut that's live now (hyprctl binds -j),
// searchable, with where it comes from (~/.config/hypr/user/binds.lua, a plugin's
// shortcuts in plugins.lua, another user/*.lua file). Shortcuts written on one line of
// binds.lua can get new keys or be removed here, and new ones are added to binds.lua
// with its bind() helper. Every change is checked with ~/.config/hypr/check.sh and undone
// if Hyprland rejects it, then the config is reloaded.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "parts"
import "parts/Memo.js" as Memo
import "../../../Common/KeyUtils.js" as KeyUtils

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    readonly property string home: Quickshell.env("HOME")
    readonly property string hyprDir: (Quickshell.env("XDG_CONFIG_HOME") || home + "/.config") + "/hypr"
    readonly property string bindsFile: hyprDir + "/user/binds.lua"

    property var binds: Memo.get("Shortcuts.binds", [])     // hyprctl binds -j
    property var sources: Memo.get("Shortcuts.sources", ({})) // string literal -> [{file, line, text}]
    property string query: Memo.get("Shortcuts.query", "")
    property bool showAll: Memo.get("Shortcuts.all", false)
    property int openIndex: -1
    property bool adding: Memo.get("Shortcuts.adding", false)
    property bool busy: false
    property string message: ""
    property bool failed: false
    property string armed: ""

    // ---- reading ---------------------------------------------------------------------------
    Component.onCompleted: refresh()
    function refresh() {
        bindsReader.running = true;
        filesReader.running = true;
    }
    Process {
        id: bindsReader
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: { try { list.binds = Memo.put("Shortcuts.binds", JSON.parse(text)); } catch (e) {} }
        }
    }
    Process {
        id: filesReader
        command: ["sh", "-c", 'for f in "$1"/user/*.lua; do printf "\\n@@FILE %s\\n" "$f"; cat "$f"; done', "sh", list.hyprDir]
        stdout: StdioCollector {
            onStreamFinished: list.sources = Memo.put("Shortcuts.sources", list.parseSources(text))
        }
    }
    // Every string literal in the user files, with the lines it's on: a bind's description
    // finds its line this way (the one that also names its key, when two share a description).
    function parseSources(text) {
        const out = {};
        let file = "", n = 0;
        for (const line of text.split("\n")) {
            if (line.startsWith("@@FILE ")) {
                file = line.slice(7);
                n = 0;
                continue;
            }
            n++;
            if (!file)
                continue;
            const re = /"((?:[^"\\]|\\.)*)"|'((?:[^'\\]|\\.)*)'/g;
            let m;
            while ((m = re.exec(line)) !== null) {
                const s = m[1] !== undefined ? m[1] : m[2];
                if (s)
                    (out[s] = out[s] || []).push({ file: file, line: n, text: line });
            }
        }
        return out;
    }

    // ---- showing -----------------------------------------------------------------------------
    readonly property var keyNames: ({
        "Return": "Enter", "space": "Space", "TAB": "Tab", "slash": "/", "comma": ",", "period": ".", "equal": "=",
        "minus": "−", "grave": "`", "semicolon": ";", "apostrophe": "'", "bracketleft": "[", "bracketright": "]",
        "backslash": "\\", "Print": "Print Screen", "Escape": "Esc", "BackSpace": "Backspace",
        "left": "←", "right": "→", "up": "↑", "down": "↓",
        "mouse:272": "Left drag", "mouse:273": "Right drag", "mouse:274": "Middle click",
        "mouse:275": "Back button", "mouse:276": "Forward button", "mouse_down": "Scroll down", "mouse_up": "Scroll up",
        "XF86AudioRaiseVolume": "Volume up", "XF86AudioLowerVolume": "Volume down", "XF86AudioMute": "Mute",
        "XF86AudioMicMute": "Mic mute", "XF86MonBrightnessUp": "Brightness up", "XF86MonBrightnessDown": "Brightness down",
        "XF86AudioNext": "Next track", "XF86AudioPrev": "Previous track", "XF86AudioPlay": "Play", "XF86AudioPause": "Pause"
    })
    function keysOf(b) {
        const m = b.modmask || 0;
        const mods = [];
        if (m & 64) mods.push("Super");
        if (m & 4) mods.push("Ctrl");
        if (m & 8) mods.push("Alt");
        if (m & 1) mods.push("Shift");
        const k = String(b.key || "");
        const key = keyNames[k] || (k.startsWith("XF86") ? k.slice(4) : k.length === 1 ? k.toUpperCase() : k);
        return mods.concat([key]).join(" + ");
    }
    function originOf(b) {
        const all = b.description ? (sources[b.description] || []) : [];
        const key = String(b.key || "").toLowerCase();
        const named = all.find(o => o.text.toLowerCase().includes(key));
        const s = named || all[0];
        if (!s)
            return { label: "", file: "", line: 0, text: "", plugin: "", editable: false };
        const name = s.file.split("/").pop();
        const plugin = name === "plugins.lua" ? ((/archelon-plugin run ([a-z0-9-]+)/.exec(s.text) || [])[1] || "") : "";
        // One bind() on one line of binds.lua: its keys can change, it can go.
        const editable = !!named && s.file === bindsFile && /^bind\(.*\)\s*(--.*)?$/.test(s.text);
        return { label: plugin ? "the " + plugin + " plugin" : name, file: s.file, line: s.line, text: s.text, plugin: plugin, editable: editable };
    }
    readonly property var shown: {
        const q = query.trim().toLowerCase();
        const out = [];
        for (let i = 0; i < binds.length; i++) {
            const b = binds[i];
            if (b.submap)
                continue;
            const keys = keysOf(b);
            const desc = b.description || "";
            if (q && !(desc.toLowerCase().includes(q) || keys.toLowerCase().includes(q) || String(b.key).toLowerCase() === q))
                continue;
            out.push({ i: i, keys: keys, desc: desc || (b.dispatcher + " " + (b.arg || "")).trim() });
        }
        return out;
    }
    readonly property int limit: 12

    // ---- changing binds.lua ----------------------------------------------------------------
    // The first argument of a one-line bind(...): up to the first comma outside brackets
    // and strings.
    function withKeys(text, keys) {
        const start = text.indexOf("bind(") + 5;
        let depth = 0, quote = "";
        for (let i = start; i < text.length; i++) {
            const c = text[i];
            if (quote) {
                if (c === "\\") i++;
                else if (c === quote) quote = "";
            } else if (c === '"' || c === "'") quote = c;
            else if (c === "(" || c === "{" || c === "[") depth++;
            else if (c === ")" || c === "}" || c === "]") depth--;
            else if (c === "," && depth === 0)
                return text.slice(0, start) + JSON.stringify(keys) + text.slice(i);
        }
        return "";
    }
    function lua(s) { return JSON.stringify(String(s)); }
    function change(mode, line, expected, replacement, done) {
        busy = true;
        message = "";
        editor.done = done || null;
        editor.command = ["python3", "-I", "-c", editScript, bindsFile, mode, String(line), expected, replacement,
                          hyprDir + "/check.sh"];
        editor.running = true;
    }
    Process {
        id: editor
        property var done: null
        stdout: StdioCollector { id: editOut }
        stderr: StdioCollector { id: editErr }
        onExited: code => {
            list.busy = false;
            list.failed = code !== 0;
            list.message = code === 0 ? "Saved and reloaded" : ("Not saved: " + (editErr.text || editOut.text || "exit " + code).trim().split("\n").slice(-3).join(" "));
            if (code === 0 && editor.done)
                editor.done();
            list.refresh();
        }
    }
    // Edit binds.lua: replace or delete line N (only if it still reads as expected) or add a
    // line before the "if #failed" report at its end. Then check the whole config; if
    // Hyprland rejects it, put the file back.
    readonly property string editScript: "import os, pathlib, subprocess, sys\n"
        + "path, mode, n, expected, new, check = sys.argv[1:7]\n"
        + "p = pathlib.Path(path)\n"
        + "old = p.read_text()\n"
        + "lines = old.split('\\n')\n"
        + "n = int(n)\n"
        + "if mode in ('replace', 'delete'):\n"
        + "    if n < 1 or n > len(lines) or lines[n - 1] != expected:\n"
        + "        sys.exit('binds.lua changed since it was read; look again')\n"
        + "    if mode == 'replace':\n"
        + "        lines[n - 1] = new\n"
        + "    else:\n"
        + "        del lines[n - 1]\n"
        + "else:\n"
        + "    at = next((i for i, l in enumerate(lines) if l.startswith('if #failed')), None)\n"
        + "    add = ([] if any(l.strip() == '-- Added in Settings' for l in lines) else ['-- Added in Settings']) + [new]\n"
        + "    if at is None:\n"
        + "        while lines and lines[-1] == '':\n"
        + "            lines.pop()\n"
        + "        lines += [''] + add + ['']\n"
        + "    else:\n"
        + "        while at > 0 and lines[at - 1] == '':\n"
        + "            at -= 1\n"
        + "        lines[at:at] = [''] + add\n"
        + "tmp = p.with_name(p.name + '.settings-tmp')\n"
        + "tmp.write_text('\\n'.join(lines))\n"
        + "os.replace(tmp, p)\n"
        + "if os.access(check, os.X_OK):\n"
        + "    r = subprocess.run([check, '--reload'], capture_output=True, text=True)\n"
        + "    if r.returncode != 0:\n"
        + "        p.write_text(old)\n"
        + "        subprocess.run([check, '--reload'], capture_output=True)\n"
        + "        sys.exit(r.stdout + r.stderr)\n"
        + "else:\n"
        + "    subprocess.run(['hyprctl', 'reload'], capture_output=True)\n"

    // ---- recording keys ------------------------------------------------------------------------
    // Press the keys; the result is in Hyprland's form ("SUPER + SHIFT + X"). Shortcuts that
    // are already bound fire instead of being recorded: type those into the box.
    component Recorder: Rectangle {
        id: rec
        property string keys: ""
        property bool listening: false
        signal recorded(string keys)
        width: 220
        height: 32
        radius: list.ui.radius
        color: Qt.rgba(list.ui.text.r, list.ui.text.g, list.ui.text.b, 0.07)
        border.color: rec.listening ? list.ui.accent : "transparent"
        focus: listening
        Text {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.right: recIcon.left
            anchors.verticalCenter: parent.verticalCenter
            text: rec.listening ? "Press the keys…" : (rec.keys || "Click, then press the keys")
            font.family: rec.keys && !rec.listening ? list.ui.mono : list.ui.font
            font.pixelSize: 13
            color: rec.keys && !rec.listening ? list.ui.text : list.ui.muted
            elide: Text.ElideRight
        }
        Text {
            id: recIcon
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: "keyboard"
            font.family: list.ui.iconFont
            font.pixelSize: 18
            color: rec.listening ? list.ui.accent : list.ui.muted
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: { rec.listening = true; rec.forceActiveFocus(); }
        }
        onActiveFocusChanged: if (!activeFocus) listening = false
        Keys.onPressed: event => {
            event.accepted = true;
            if ([16777248, 16777249, 16777250, 16777251, 16777299, 16777300].includes(event.key))
                return;                                       // a modifier on its own: wait for the key
            const mods = KeyUtils.modsFromEvent(event.modifiers);
            if (event.key === Qt.Key_Escape && mods.length === 0) {
                rec.listening = false;
                return;
            }
            const key = KeyUtils.xkbKeyFromQtKey(event.key, !!(event.modifiers & Qt.KeypadModifier), mods.includes("Shift"), event.nativeScanCode);
            if (!key)
                return;
            const order = ["Super", "Ctrl", "Alt", "Shift"].filter(m => mods.includes(m)).map(m => m.toUpperCase());
            rec.keys = order.concat([key]).join(" + ");
            rec.listening = false;
            rec.recorded(rec.keys);
        }
    }

    // ---- the list ------------------------------------------------------------------------------
    Item {
        width: list.width
        height: 56
        Text {
            id: glyph
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            text: "search"
            font.family: list.ui.iconFont
            font.pixelSize: 22
            color: list.ui.muted
        }
        Field {
            anchors.left: glyph.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            ui: list.ui
            text: list.query
            placeholder: list.binds.length ? "Search " + list.binds.length + " shortcuts" : "Reading the shortcuts…"
            onEdited: t => { list.query = Memo.put("Shortcuts.query", t); list.openIndex = -1; }
        }
    }
    Repeater {
        model: list.showAll || list.query.trim() ? list.shown : list.shown.slice(0, list.limit)
        Column {
            id: sc
            required property var modelData
            readonly property var bind: list.binds[modelData.i] || ({})
            readonly property var origin: list.originOf(bind)
            readonly property bool open: list.openIndex === modelData.i
            property string newKeys: ""
            width: list.width

            Line {
                ui: list.ui
                icon: sc.bind.mouse || String(sc.bind.key).startsWith("mouse") ? "mouse" : sc.origin.plugin ? "extension" : "keyboard"
                title: sc.modelData.desc
                detail: sc.modelData.keys + (sc.origin.label ? " · " + sc.origin.label : "")
                onClicked: { list.openIndex = sc.open ? -1 : sc.modelData.i; list.armed = ""; list.message = ""; }
            }
            Column {
                visible: sc.open
                width: parent.width
                Note {
                    ui: list.ui
                    x: 36
                    width: parent.width - 36
                    text: sc.origin.plugin ? "Added by the " + sc.origin.plugin + " plugin. Turn the plugin off (Beacon › Plugins) to drop it."
                        : sc.origin.file ? "In " + sc.origin.file.replace(list.home, "~") + ", line " + sc.origin.line + "."
                                           + (sc.origin.editable ? "" : " Written across several lines there, so change it in the file.")
                        : "Made by a loop in your Hyprland config (most likely in ~/.config/hypr/user/binds.lua); change it there."
                }
                Option {
                    visible: sc.origin.editable
                    ui: list.ui
                    indent: 54
                    label: "New keys"
                    Row {
                        spacing: 6
                        Recorder {
                            onRecorded: k => sc.newKeys = k
                        }
                        Pill {
                            ui: list.ui
                            label: "Save"
                            primary: true
                            enabled: !!sc.newKeys && !list.busy
                            onClicked: {
                                const text = list.withKeys(sc.origin.text, sc.newKeys);
                                if (text)
                                    list.change("replace", sc.origin.line, sc.origin.text, text, () => { list.openIndex = -1; });
                            }
                        }
                    }
                }
                Option {
                    visible: !sc.origin.plugin
                    ui: list.ui
                    indent: 54
                    label: list.armed === sc.origin.text ? "Press again to remove this shortcut" : ""
                    Row {
                        spacing: 6
                        Pill {
                            ui: list.ui
                            label: "Open the file"
                            onClicked: {
                                const file = sc.origin.file || list.bindsFile;
                                Quickshell.execDetached(["archelon-terminal", "--title=" + file.split("/").pop(), "--", "sh", "-c",
                                                         'exec "${EDITOR:-nano}" +"$1" "$2"', "sh", String(sc.origin.line || 1), file]);
                            }
                        }
                        Pill {
                            visible: sc.origin.editable
                            ui: list.ui
                            label: "Remove"
                            danger: true
                            enabled: !list.busy
                            onClicked: {
                                if (list.armed !== sc.origin.text)
                                    return list.armed = sc.origin.text;
                                list.change("delete", sc.origin.line, sc.origin.text, "", () => { list.openIndex = -1; });
                            }
                        }
                    }
                }
            }
        }
    }
    Line {
        visible: !list.query.trim() && list.shown.length > list.limit
        ui: list.ui
        icon: list.showAll ? "expand_less" : "expand_more"
        title: list.showAll ? "Show fewer" : "Show all " + list.shown.length
        onClicked: list.showAll = Memo.put("Shortcuts.all", !list.showAll)
    }
    Note {
        visible: !!list.message
        ui: list.ui
        color: list.failed ? "#ef4444" : list.ui.muted
        text: list.message
    }

    // ---- adding one ----------------------------------------------------------------------------
    Line {
        ui: list.ui
        icon: "add"
        title: "Add a shortcut"
        detail: "Runs a command; saved in binds.lua"
        busy: list.busy
        onClicked: list.adding = Memo.put("Shortcuts.adding", !list.adding)
    }
    Column {
        id: addForm
        visible: list.adding
        width: list.width
        property string keys: ""
        property string run: ""
        property string desc: ""
        Option {
            ui: list.ui
            indent: 54
            label: "Keys"
            detail: "Press them, or type e.g. SUPER + ALT + T"
            Row {
                spacing: 6
                Recorder {
                    keys: addForm.keys
                    onRecorded: k => addForm.keys = k
                }
                Field {
                    ui: list.ui
                    width: 150
                    mono: true
                    text: addForm.keys
                    placeholder: "or type them"
                    onEdited: t => addForm.keys = t
                }
            }
        }
        Option {
            ui: list.ui
            indent: 54
            label: "Runs"
            Field {
                ui: list.ui
                width: 300
                mono: true
                text: addForm.run
                placeholder: "a command, e.g. firefox --private-window"
                onEdited: t => addForm.run = t
            }
        }
        Option {
            ui: list.ui
            indent: 54
            label: "What it does"
            detail: "Shown here and in the cheat sheet"
            Field {
                ui: list.ui
                width: 300
                text: addForm.desc
                placeholder: "e.g. Private browser window"
                onEdited: t => addForm.desc = t
            }
        }
        Option {
            ui: list.ui
            indent: 54
            label: ""
            Pill {
                ui: list.ui
                label: "Add"
                primary: true
                enabled: !!addForm.keys.trim() && !!addForm.run.trim() && !!addForm.desc.trim() && !list.busy
                onClicked: list.change("add", 0, "",
                    "bind(" + list.lua(addForm.keys.trim()) + ", hl.dsp.exec_cmd(" + list.lua(addForm.run.trim()) + "), " + list.lua(addForm.desc.trim()) + ")",
                    () => { addForm.keys = ""; addForm.run = ""; addForm.desc = ""; list.adding = Memo.put("Shortcuts.adding", false); })
            }
        }
    }
}
