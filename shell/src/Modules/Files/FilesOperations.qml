pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Common as DC
import qs.DCommon.Widgets
import qs.DCommon.FileBrowser

// Copies, moves and the like that are taking a while: a card each, with how far along it
// is, how long is left, and a button to stop it. Quick ones never show (under 600 ms).
Column {
    id: root

    property double now: Date.now()

    width: 340
    spacing: DC.Style.spacingS

    Timer {
        interval: 250
        repeat: true
        running: FilesApp.running.length > 0
        onTriggered: root.now = Date.now()
    }

    Repeater {
        model: FilesApp.operations.filter(op => op.kind !== "put" || op.total > 0)

        Rectangle {
            id: card

            required property var modelData
            readonly property var op: modelData
            readonly property bool show: op.running && root.now - op.startedAt > 600 || op.conflict !== null

            width: root.width
            height: show ? body.implicitHeight + DC.Style.spacingM * 2 : 0
            visible: height > 0
            opacity: show ? 1 : 0
            radius: DC.Style.cornerRadiusL
            color: DC.Style.floatingWindowNestedSurface
            border.width: 1
            border.color: DC.Style.withAlpha(DC.Style.outline, 0.18)

            Behavior on opacity {
                NumberAnimation {
                    duration: DC.Style.shortDuration
                }
            }

            Column {
                id: body

                x: DC.Style.spacingL
                y: DC.Style.spacingM
                width: parent.width - DC.Style.spacingL - DC.Style.spacingS
                spacing: DC.Style.spacingS

                Item {
                    width: parent.width
                    height: 30

                    DIcon {
                        id: kindIcon

                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        name: ({
                                "copy": "content_copy",
                                "move": "drive_file_move",
                                "trash": "delete",
                                "delete": "delete_forever",
                                "empty-trash": "delete_forever",
                                "compress": "folder_zip",
                                "extract": "unarchive",
                                "restore": "restore_from_trash"
                            })[card.op.kind] || "sync"
                        size: 20
                        color: DC.Style.primary
                    }

                    StyledText {
                        anchors.left: kindIcon.right
                        anchors.leftMargin: DC.Style.spacingS
                        anchors.right: stop.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: card.op.label
                        font.pixelSize: DC.Style.fontSizeMedium
                        font.weight: DC.Style.fontWeightMedium
                        color: DC.Style.surfaceText
                        elide: Text.ElideMiddle
                    }

                    DActionButton {
                        id: stop

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        buttonSize: 28
                        iconSize: 16
                        iconName: "close"
                        iconColor: DC.Style.surfaceTextSecondary
                        tooltipText: I18n.tr("Stop")
                        onClicked: card.op.cancel()
                    }
                }

                // The bar: a sweep while it's still counting what to do.
                Rectangle {
                    width: parent.width - DC.Style.spacingS
                    height: 6
                    radius: 3
                    clip: true
                    color: DC.Style.withAlpha(DC.Style.primary, 0.15)

                    Rectangle {
                        visible: card.op.fraction >= 0
                        width: parent.width * Math.max(0, card.op.fraction)
                        height: parent.height
                        radius: 3
                        color: DC.Style.primary

                        Behavior on width {
                            NumberAnimation {
                                duration: 240
                            }
                        }
                    }

                    Rectangle {
                        id: sweep

                        visible: card.op.fraction < 0
                        width: parent.width * 0.3
                        height: parent.height
                        radius: 3
                        color: DC.Style.primary

                        NumberAnimation on x {
                            running: sweep.visible
                            from: -sweep.width
                            to: sweep.parent.width
                            duration: 1100
                            loops: Animation.Infinite
                        }
                    }
                }

                StyledText {
                    width: parent.width
                    font.pixelSize: DC.Style.fontSizeSmall
                    color: DC.Style.surfaceTextSecondary
                    elide: Text.ElideMiddle
                    text: {
                        const op = card.op;
                        if (op.conflict)
                            return I18n.tr("Waiting: something with the same name is there");
                        if (op.total > 0) {
                            const elapsed = (root.now - op.startedAt) / 1000;
                            const rate = op.done / Math.max(0.5, elapsed);
                            const left = rate > 0 ? (op.total - op.done) / rate : -1;
                            const eta = left < 0 ? "" : left < 60 ? I18n.tr("%1 s left").arg(Math.max(1, Math.round(left))) : I18n.tr("%1 min left").arg(Math.round(left / 60));
                            return I18n.tr("%1 of %2").arg(FileFormat.size(op.done)).arg(FileFormat.size(op.total)) + (rate > 0 ? " · " + FileFormat.size(rate) + "/s" : "") + (eta ? " · " + eta : "");
                        }
                        if (op.totalFiles > 0)
                            return I18n.tr("%1 of %2").arg(op.files).arg(op.totalFiles);
                        return op.current ? FilePaths.baseName(op.current) : I18n.tr("Working…");
                    }
                }
            }
        }
    }
}
