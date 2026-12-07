// Updates (replaces Modules/DBar/Popouts/SystemUpdatePopout): Archelon's own update status
// (archelon-update --status, as Settings › System › Updates reads it) and the package
// updates the bar counts (SystemUpdateService), with Update now: archelon-update in a
// terminal, where it can ask for your password.
//
// DMSShell creates it in `systemUpdateLoader`; PopoutService.openSystemUpdate /
// toggleSystemUpdate / closeSystemUpdate, the bar's update widget and
// `archelon-shell ipc call systemupdater ...` open it.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.DCommon.Common
import qs.Services
import qs.Widgets

DPopout {
    id: root

    layerNamespace: "archelon:updates"
    property var triggerScreen: null
    // The old popout's: DMSShell read it to reopen after an upgrade; nothing to reopen here.
    property bool _reopenAfterUpgrade: false

    popupWidth: 360
    popupHeight: contentLoader.item ? contentLoader.item.implicitHeight : 320
    triggerWidth: 40
    positioning: ""
    screen: triggerScreen
    shouldBeVisible: false
    contentHandlesKeys: true

    Ref {
        service: SystemUpdateService
    }

    onBackgroundClicked: close()
    onShouldBeVisibleChanged: {
        if (!shouldBeVisible)
            return;
        refresh();
        Qt.callLater(() => contentLoader.item?.forceActiveFocus());
    }

    readonly property var ui: ({
        surface: Theme.surfaceContainer,
        alpha: SettingsData.popupTransparency,
        text: Theme.surfaceText,
        muted: Theme.surfaceVariantText,
        accent: Theme.primary,
        onAccent: Theme.primaryText,
        danger: Theme.error,
        font: Theme.fontFamily,
        mono: Theme.monoFontFamily,
        iconFont: Fonts.icons,
        radius: Theme.cornerRadius
    })

    property var status: ({ state: "", title: "Checking…", lines: [] })
    function parse(text) {
        const s = JSON.parse(text);
        const lines = ["Archelon " + s.system + (s.latest && s.latest !== s.system ? " · " + s.latest + " is out" : "")];
        if (s.unfinished)
            lines.push(s.error ? s.error.charAt(0).toUpperCase() + s.error.slice(1) : "The last update was interrupted");
        if (s.warning)
            lines.push(s.warning.charAt(0).toUpperCase() + s.warning.slice(1));
        if (s.pending)
            lines.push(s.pending + " system " + (s.pending === 1 ? "fix waits" : "fixes wait") + " for the next update");
        lines.push(s.auto ? "Checked automatically" : "Checked when you ask");
        const title = s.unfinished ? "The last update didn't finish" : s.needed ? "An update is ready" : "Up to date";
        return { state: s.needed ? "warn" : "on", title: title, lines: lines, notes: s.notesUrl || "" };
    }
    function refresh() {
        if (reader.running)
            return;
        status = { state: "", title: "Checking…", lines: [] };
        reader.running = true;
    }
    // archelon-update missing or failing: say so instead of "Checking…" for ever.
    Timer {
        id: unanswered
        interval: 800
        onTriggered: if (root.status.title === "Checking…") root.status = { state: "", title: "Archelon's update status isn't available", lines: [] }
    }
    Process {
        id: reader
        command: ["archelon-update", "--status"]
        onRunningChanged: if (!running) unanswered.restart()
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.status = root.parse(text);
                } catch (e) {
                    root.status = { state: "", title: "Archelon's update status isn't available", lines: [] };
                }
            }
        }
    }

    readonly property var packages: ({
        available: SystemUpdateService.sysupdateAvailable,
        checking: SystemUpdateService.isChecking,
        error: SystemUpdateService.hasError ? (SystemUpdateService.errorMessage || "unknown error") : "",
        count: SystemUpdateService.updateCount,
        names: (SystemUpdateService.availableUpdates || []).map(p => p.name)
    })

    content: Component {
        UpdatesView {
            ui: root.ui
            status: root.status
            packages: root.packages
            onUpdateNow: {
                root.close();
                Quickshell.execDetached(["archelon-terminal", "--title=Update", "--hold", "--", "archelon-update"]);
            }
            onCheckAgain: {
                root.refresh();
                if (!SystemUpdateService.isChecking)
                    SystemUpdateService.checkForUpdates();
            }
            onNotesRequested: {
                root.close();
                Qt.openUrlExternally(root.status.notes);
            }
            onSettingsRequested: {
                root.close();
                Qt.callLater(() => PopoutService.openSettingsWithTab("system"));
            }
            onCloseRequested: root.close()
        }
    }
}
