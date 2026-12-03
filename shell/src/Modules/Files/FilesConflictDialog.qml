pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Common as DC
import qs.DCommon.Widgets
import qs.DCommon.FileBrowser

// A copy or move found something of the same name where it's going: the two side by side,
// and what to do (for this one, or with "for all", the rest too).
DDialog {
    id: root

    property var op: null
    readonly property var conflict: op ? op.conflict : null
    readonly property var source: conflict ? conflict.source : null
    readonly property var target: conflict ? conflict.target : null
    readonly property bool bothFolders: (source?.isDir ?? false) && (target?.isDir ?? false)
    property bool all: false

    signal finished

    function answer(choice) {
        if (op)
            op.answer(choice, all);
        all = false;
    }

    embedded: false
    opened: conflict !== null
    maximumWidth: 520
    closeEnabled: true
    title: bothFolders ? I18n.tr("Merge “%1”?").arg(target?.name ?? "") : I18n.tr("Replace “%1”?").arg(target?.name ?? "")
    supportingText: bothFolders ? I18n.tr("A folder with this name is already there. Merging puts the files from both together, and asks about any that clash.") : I18n.tr("Something with this name is already in “%1”.").arg(FilePaths.baseName(FilePaths.parentOf(target?.path ?? "")))
    onAccepted: answer(bothFolders ? "merge" : "replace")
    onRejected: answer("cancel")
    onOpenedChanged: {
        if (opened)
            Qt.callLater(() => keepBoth.forceActiveFocus());
        else
            finished();
    }

    component Side: Rectangle {
        id: side

        property string heading: ""
        property var item: null

        width: (parent.width - DC.Style.spacingS) / 2
        height: 84
        radius: DC.Style.cornerRadiusL
        color: DC.Style.floatingWindowNestedSurface

        FileIcon {
            id: icon

            anchors.left: parent.left
            anchors.leftMargin: DC.Style.spacingM
            anchors.verticalCenter: parent.verticalCenter
            size: 36
            iconName: side.item?.isDir ? "inode-directory" : "text-x-generic"
        }

        Column {
            anchors.left: icon.right
            anchors.leftMargin: DC.Style.spacingM
            anchors.right: parent.right
            anchors.rightMargin: DC.Style.spacingM
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            StyledText {
                text: side.heading
                font.pixelSize: DC.Style.fontSizeSmall
                font.weight: DC.Style.fontWeightMedium
                color: DC.Style.primary
            }

            StyledText {
                width: parent.width
                text: side.item?.isDir ? I18n.tr("Folder") : FileFormat.size(side.item?.size ?? 0)
                font.pixelSize: DC.Style.fontSizeMedium
                color: DC.Style.surfaceText
                elide: Text.ElideRight
            }

            StyledText {
                width: parent.width
                text: side.item ? FileFormat.modified(side.item.mtimeMs) : ""
                font.pixelSize: DC.Style.fontSizeSmall
                color: DC.Style.surfaceTextSecondary
                elide: Text.ElideRight
            }
        }
    }

    Row {
        width: parent.width
        spacing: DC.Style.spacingS

        Side {
            heading: I18n.tr("Already there")
            item: root.target
        }

        Side {
            heading: I18n.tr("Coming in")
            item: root.source
        }
    }

    DToggle {
        width: parent.width
        text: I18n.tr("Do this for every clash")
        checked: root.all
        onToggled: checked => root.all = checked
    }

    actions: [
        DButton {
            text: I18n.tr("Stop")
            variant: "text"
            onClicked: root.answer("cancel")
        },
        DButton {
            text: I18n.tr("Skip")
            variant: "text"
            onClicked: root.answer("skip")
        },
        DButton {
            id: keepBoth

            text: I18n.tr("Keep Both")
            variant: "tonal"
            onClicked: root.answer("rename")
        },
        DButton {
            text: root.bothFolders ? I18n.tr("Merge") : I18n.tr("Replace")
            onClicked: root.answer(root.bothFolders ? "merge" : "replace")
        }
    ]
}
