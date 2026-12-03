pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Common as DC
import qs.DCommon.Widgets

// Every key Files knows, in two columns.
DDialog {
    id: root

    readonly property var groups: [
        {
            "title": I18n.tr("Windows and tabs"),
            "keys": [["Ctrl + N", I18n.tr("New window")], ["Ctrl + T", I18n.tr("New tab")], ["Ctrl + W", I18n.tr("Close tab")], ["Ctrl + Tab", I18n.tr("Next tab")], ["Alt + 1…9", I18n.tr("Go to tab")], ["F3", I18n.tr("Split view")], ["Tab", I18n.tr("Other side of the split")], ["F9", I18n.tr("Sidebar")], ["Ctrl + Q", I18n.tr("Close window")]]
        },
        {
            "title": I18n.tr("Going places"),
            "keys": [["Alt + ←  →", I18n.tr("Back, forward")], ["Alt + ↑", I18n.tr("Enclosing folder")], ["Backspace", I18n.tr("Enclosing folder")], ["Alt + Home", I18n.tr("Home")], ["Ctrl + L", I18n.tr("Type a location")], ["Ctrl + F", I18n.tr("Search")], ["Ctrl + D", I18n.tr("Add to sidebar")], ["Type", I18n.tr("Jump to a name")]]
        },
        {
            "title": I18n.tr("Files"),
            "keys": [["Enter", I18n.tr("Open")], ["Ctrl + Enter", I18n.tr("Open in new tab")], ["F2", I18n.tr("Rename")], ["Ctrl + Shift + N", I18n.tr("New folder")], ["Ctrl + C  X  V", I18n.tr("Copy, cut, paste")], ["Ctrl + Shift + C", I18n.tr("Copy path")], ["Delete", I18n.tr("Move to Trash")], ["Shift + Delete", I18n.tr("Delete for good")], ["Ctrl + Z", I18n.tr("Undo")], ["Ctrl + I", I18n.tr("Properties")], ["F4", I18n.tr("Terminal here")]]
        },
        {
            "title": I18n.tr("View"),
            "keys": [["Ctrl + 1  2  3", I18n.tr("List, icons, columns")], ["Ctrl + +  −", I18n.tr("Bigger, smaller")], ["Ctrl + H", I18n.tr("Hidden files")], ["Space", I18n.tr("Preview")], ["Ctrl + A", I18n.tr("Select all")], ["Ctrl + Shift + A", I18n.tr("Invert selection")], ["F5", I18n.tr("Reload")]]
        }
    ]

    embedded: false
    opened: false
    maximumWidth: 760
    title: I18n.tr("Keyboard Shortcuts")
    acceptEnabled: false
    onOpenedChanged: {
        if (opened)
            Qt.callLater(() => root.forceActiveFocus());
    }

    Row {
        width: parent.width
        spacing: DC.Style.spacingXL

        Repeater {
            model: 2

            Column {
                id: col

                required property int index

                width: (parent.width - DC.Style.spacingXL) / 2
                spacing: DC.Style.spacingL

                Repeater {
                    model: root.groups.filter((g, i) => i % 2 === col.index)

                    Column {
                        id: group

                        required property var modelData

                        width: col.width
                        spacing: DC.Style.spacingXS

                        StyledText {
                            text: group.modelData.title
                            font.pixelSize: DC.Style.fontSizeSmall
                            font.weight: DC.Style.fontWeightMedium
                            color: DC.Style.primary
                            bottomPadding: 2
                        }

                        Repeater {
                            model: group.modelData.keys

                            Item {
                                id: line

                                required property var modelData

                                width: group.width
                                height: 28

                                StyledText {
                                    anchors.left: parent.left
                                    anchors.right: keycap.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: line.modelData[1]
                                    font.pixelSize: DC.Style.fontSizeMedium
                                    color: DC.Style.surfaceText
                                    elide: Text.ElideRight
                                }

                                DKeycap {
                                    id: keycap

                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: line.modelData[0]
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    actions: [
        DButton {
            text: I18n.tr("Close")
            variant: "tonal"
            onClicked: root.rejected()
        }
    ]
}
