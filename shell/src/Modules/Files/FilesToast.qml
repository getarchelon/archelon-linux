import QtQuick
import qs.Common
import qs.DCommon.Common as DC
import qs.DCommon.Widgets

// A line at the bottom saying what just happened, with Undo when it can be taken back.
Rectangle {
    id: root

    property string text: ""
    property bool canUndo: false
    property bool shown: false

    function show(message, undo) {
        text = message;
        canUndo = undo === true;
        shown = true;
        hideTimer.restart();
    }

    width: Math.min(row.implicitWidth + DC.Style.spacingL * 2, 560)
    height: 44
    radius: 22
    color: DC.Style.inverseSurface
    opacity: shown ? 1 : 0
    visible: opacity > 0
    scale: shown ? 1 : 0.94

    Behavior on opacity {
        NumberAnimation {
            duration: DC.Style.shortDuration
            easing.type: Easing.OutCubic
        }
    }

    Behavior on scale {
        NumberAnimation {
            duration: DC.Style.shortDuration
            easing.type: Easing.OutCubic
        }
    }

    Timer {
        id: hideTimer

        interval: root.canUndo ? 6000 : 3200
        onTriggered: root.shown = false
    }

    HoverHandler {
        onHoveredChanged: hovered ? hideTimer.stop() : hideTimer.restart()
    }

    Row {
        id: row

        anchors.centerIn: parent
        spacing: DC.Style.spacingM

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 420)
            text: root.text
            font.pixelSize: DC.Style.fontSizeMedium
            color: DC.Style.inverseOnSurface
            elide: Text.ElideMiddle
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.canUndo
            text: I18n.tr("Undo")
            font.pixelSize: DC.Style.fontSizeMedium
            font.weight: DC.Style.fontWeightMedium
            color: DC.Style.primaryContainer

            TapHandler {
                onTapped: {
                    root.shown = false;
                    FilesApp.undo();
                }
            }

            HoverHandler {
                cursorShape: Qt.PointingHandCursor
            }
        }
    }
}
