pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.DCommon.Common as DC
import qs.DCommon.Widgets
import qs.DCommon.FileBrowser

// What something is: its size (a folder's counted as you watch), where it is, when it
// changed, who owns it, whether it runs, and what opens it.
DDialog {
    id: root

    property var entries: []
    readonly property var first: entries.length > 0 ? entries[0] : null
    readonly property bool single: entries.length === 1
    property var usage: null       // files-op du: files, dirs, bytes, free, capacity
    property bool counting: false
    property var apps: null        // files-op apps: mime, default, apps
    property bool executable: false

    signal openWithRequested(var paths)
    signal finished

    function show(list) {
        list = list.filter(e => !!e);
        if (list.length === 0)
            return;
        entries = list;
        usage = null;
        apps = null;
        executable = single && !first.isDir && (parseInt(first.mode || "0", 8) & 0o100) !== 0;
        opened = true;
        counting = true;
        duProc.command = [FilesApp.opPath, "du"].concat(list.map(e => e.path));
        duProc.running = true;
        if (single && !first.isDir)
            FilesApp.query("apps", [first.path], r => root.apps = r);
        Qt.callLater(() => closeButton.forceActiveFocus());
    }

    function close() {
        duProc.running = false;
        opened = false;
        finished();
    }

    // 755 -> "Owner can read, write and open · others can read and open (755)"
    function permissions(mode) {
        const m = parseInt(mode || "", 8);
        if (isNaN(m))
            return "";
        const words = bits => {
            const out = [];
            if (bits & 4)
                out.push(I18n.tr("read"));
            if (bits & 2)
                out.push(I18n.tr("write"));
            if (bits & 1)
                out.push(first?.isDir ? I18n.tr("open") : I18n.tr("run"));
            return out.length === 0 ? I18n.tr("nothing") : out.join(", ");
        };
        const owner = words((m >> 6) & 7), group = words((m >> 3) & 7), other = words(m & 7);
        const rest = group === other ? I18n.tr("others: %1").arg(other) : I18n.tr("group: %1 · others: %2").arg(group).arg(other);
        return I18n.tr("You: %1 · %2").arg(owner).arg(rest) + "  (" + (m & 0o777).toString(8) + ")";
    }

    function setExecutable(on) {
        const p = first.path;
        Proc.runCommand(null, ["chmod", on ? "+x" : "-x", "--", p], (out, code) => {
            if (code === 0)
                root.executable = on;
            else
                FilesApp.toast(I18n.tr("Couldn't change who can run “%1”").arg(FilePaths.baseName(p)));
        }, 0);
    }

    embedded: false
    opened: false
    maximumWidth: 480
    title: single ? (first?.name ?? "") : I18n.tr("%1 items").arg(entries.length)
    onAccepted: close()
    onRejected: close()

    Process {
        id: duProc

        stdout: SplitParser {
            onRead: line => {
                try {
                    const msg = JSON.parse(line);
                    if (msg.progress)
                        root.usage = Object.assign({}, root.usage || {}, {
                            "files": msg.progress.files,
                            "dirs": msg.progress.dirs,
                            "bytes": msg.progress.bytes
                        });
                    else if (msg.result)
                        root.usage = msg.result;
                } catch (e) {}
            }
        }
        onExited: root.counting = false
    }

    // The icon and what kind of thing it is.
    Row {
        width: parent.width
        spacing: DC.Style.spacingL

        Rectangle {
            width: 72
            height: 72
            radius: DC.Style.cornerRadiusL
            color: DC.Style.floatingWindowNestedSurface

            FileIcon {
                anchors.centerIn: parent
                size: 48
                iconName: root.single ? (root.first?.iconName ?? "") : "folder-documents"
                thumbnail: root.single ? (root.first?.thumbnail ?? "") : ""
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 72 - DC.Style.spacingL
            spacing: 2

            StyledText {
                width: parent.width
                text: root.single && root.first ? FileFormat.typeLabel(root.first) : I18n.tr("Several items")
                font.pixelSize: DC.Style.fontSizeLarge
                font.weight: DC.Style.fontWeightMedium
                color: DC.Style.surfaceText
                elide: Text.ElideRight
            }

            StyledText {
                width: parent.width
                text: {
                    const u = root.usage;
                    if (!u)
                        return I18n.tr("Counting…");
                    const what = root.single && !root.first.isDir ? "" : " · " + (u.files === 1 ? I18n.tr("1 file") : I18n.tr("%1 files").arg(u.files)) + (u.dirs > 0 ? ", " + (u.dirs === 1 ? I18n.tr("1 folder") : I18n.tr("%1 folders").arg(u.dirs)) : "");
                    return FileFormat.size(u.bytes) + what + (root.counting ? "…" : "");
                }
                font.pixelSize: DC.Style.fontSizeMedium
                color: DC.Style.surfaceTextSecondary
                elide: Text.ElideRight
            }
        }
    }

    component Fact: Item {
        id: fact

        property string label: ""
        property string value: ""
        property bool copyable: false

        width: parent?.width ?? 0
        height: Math.max(valueText.implicitHeight, 22)
        visible: value !== ""

        StyledText {
            id: labelText

            width: 110
            text: fact.label
            font.pixelSize: DC.Style.fontSizeMedium
            color: DC.Style.surfaceTextSecondary
        }

        StyledText {
            id: valueText

            anchors.left: labelText.right
            anchors.right: parent.right
            text: fact.value
            font.pixelSize: DC.Style.fontSizeMedium
            color: DC.Style.surfaceText
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight

            TapHandler {
                enabled: fact.copyable
                onDoubleTapped: FilesApp.copyText(fact.value)
            }
        }
    }

    Rectangle {
        width: parent.width
        height: facts.implicitHeight + DC.Style.spacingM * 2
        radius: DC.Style.cornerRadiusL
        color: DC.Style.floatingWindowNestedSurface

        Column {
            id: facts

            x: DC.Style.spacingL
            y: DC.Style.spacingM
            width: parent.width - DC.Style.spacingL * 2
            spacing: DC.Style.spacingS

            Fact {
                label: I18n.tr("Where")
                value: root.first ? FilePaths.parentOf(root.first.path) : ""
                copyable: true
            }

            Fact {
                label: I18n.tr("Points to")
                value: root.single && root.first?.isSymlink ? (root.first.linkTarget || I18n.tr("A link")) : ""
            }

            Fact {
                label: I18n.tr("Modified")
                value: root.single && root.first?.mtimeMs ? new Date(root.first.mtimeMs).toLocaleString(Qt.locale(), Locale.LongFormat) : ""
            }

            Fact {
                label: I18n.tr("Owner")
                value: root.first?.owner ?? ""
            }

            Fact {
                label: I18n.tr("Permissions")
                value: root.single && root.first ? root.permissions(root.first.mode) : ""
            }

            Fact {
                label: I18n.tr("Type")
                value: root.apps?.mime ?? ""
            }

            Fact {
                label: I18n.tr("Disk")
                value: root.usage && root.usage.capacity > 0 ? I18n.tr("%1 free of %2").arg(FileFormat.size(root.usage.free)).arg(FileFormat.size(root.usage.capacity)) : ""
            }
        }
    }

    // Opens with, and whether it can run as a program.
    Rectangle {
        width: parent.width
        height: 56
        radius: DC.Style.cornerRadiusL
        visible: root.single && !(root.first?.isDir ?? true)
        color: DC.Style.floatingWindowNestedSurface

        StyledText {
            anchors.left: parent.left
            anchors.leftMargin: DC.Style.spacingL
            anchors.right: changeApp.left
            anchors.verticalCenter: parent.verticalCenter
            text: {
                const a = root.apps;
                if (!a)
                    return I18n.tr("Opens with…");
                const d = (a.apps || []).find(x => x.default);
                return d ? I18n.tr("Opens with %1").arg(d.name) : I18n.tr("No app opens this yet");
            }
            font.pixelSize: DC.Style.fontSizeMedium
            color: DC.Style.surfaceText
            elide: Text.ElideRight
        }

        DButton {
            id: changeApp

            anchors.right: parent.right
            anchors.rightMargin: DC.Style.spacingM
            anchors.verticalCenter: parent.verticalCenter
            text: I18n.tr("Change…")
            variant: "text"
            onClicked: {
                const paths = root.entries.map(e => e.path);
                root.close();
                root.openWithRequested(paths);
            }
        }
    }

    DToggle {
        width: parent.width
        visible: root.single && !(root.first?.isDir ?? true)
        text: I18n.tr("Run as a program")
        description: I18n.tr("Lets it be started like an app (chmod +x)")
        checked: root.executable
        onToggled: checked => root.setExecutable(checked)
    }

    actions: [
        DButton {
            id: closeButton

            text: I18n.tr("Close")
            variant: "tonal"
            onClicked: root.close()
        }
    ]
}
