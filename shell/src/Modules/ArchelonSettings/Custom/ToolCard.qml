// A row for one of Archelon's tools: what it says about itself (a command's output, read
// by `parse`), and buttons. Actions that need a password run in a terminal.
//   status: ["archelon-secureboot", "status"]
//   parse: text => ({ state: "on"|"off"|"warn"|"", title, lines: ["...", ...] })
//   actions: [{ label, run: [...] or s => [...], terminal, show: s => bool }] (s: the parsed status)
import QtQuick
import Quickshell.Io

Item {
    id: card

    property var row: ({})
    property var ui: null
    property var controller: null

    property var status: []
    property var parse: text => ({ state: "", title: text.trim(), lines: [] })
    property var actions: []
    property var parsed: ({ state: "", title: "…", lines: [] })
    property int refreshEvery: 0       // seconds; 0: when shown and after an action

    width: parent ? parent.width : 400
    height: body.height + 28

    function refresh() {
        if (status.length)
            reader.running = true;
    }
    Component.onCompleted: refresh()

    Process {
        id: reader
        command: card.status
        stdout: StdioCollector {
            onStreamFinished: {
                try { card.parsed = card.parse(text); } catch (e) { card.parsed = { state: "warn", title: String(e), lines: [] }; }
            }
        }
    }
    Timer {
        interval: Math.max(1, card.refreshEvery) * 1000
        running: card.refreshEvery > 0 && card.visible
        repeat: true
        onTriggered: card.refresh()
    }
    // After a terminal action: look again when it's done (and a little later, for slow ones).
    Process {
        id: runner
        onExited: { card.refresh(); later.restart(); }
    }
    Timer { id: later; interval: 3000; onTriggered: card.refresh() }

    function act(a) {
        const run = typeof a.run === "function" ? a.run(card.parsed) : a.run;
        const argv = a.terminal
            ? ["archelon-terminal", "--title=" + a.label, "--hold", "--"].concat(run)
            : run;
        runner.command = argv;
        runner.running = true;
    }

    Column {
        id: body
        x: 18
        y: 14
        width: card.width - 36
        spacing: 10

        Row {
            spacing: 10
            Rectangle {
                width: 10; height: 10; radius: 5
                anchors.verticalCenter: parent.verticalCenter
                visible: card.parsed.state !== ""
                color: card.parsed.state === "on" ? "#22c55e" : card.parsed.state === "warn" ? "#f59e0b" : Qt.rgba(1, 1, 1, 0.3)
            }
            Text {
                text: card.parsed.title || ""
                font.family: card.ui ? card.ui.font : "sans"
                font.pixelSize: 15
                font.weight: Font.DemiBold
                color: card.ui ? card.ui.text : "white"
            }
        }
        Repeater {
            model: card.parsed.lines || []
            Text {
                required property string modelData
                width: body.width
                text: modelData
                wrapMode: Text.WordWrap
                font.family: card.ui ? card.ui.font : "sans"
                font.pixelSize: 13
                color: card.ui ? card.ui.muted : "gray"
            }
        }
        Flow {
            width: body.width
            spacing: 8
            visible: buttons.count > 0
            Repeater {
                id: buttons
                model: card.actions.filter(a => !a.show || a.show(card.parsed))
                Rectangle {
                    id: btn
                    required property var modelData
                    height: 32
                    width: btnText.implicitWidth + 28
                    radius: card.ui ? card.ui.radius : 6
                    color: btnMouse.containsMouse ? Qt.rgba(card.ui.accent.r, card.ui.accent.g, card.ui.accent.b, 0.28)
                                                  : Qt.rgba(card.ui.accent.r, card.ui.accent.g, card.ui.accent.b, 0.16)
                    Text {
                        id: btnText
                        anchors.centerIn: parent
                        text: btn.modelData.label
                        font.family: card.ui ? card.ui.font : "sans"
                        font.pixelSize: 13
                        color: card.ui ? card.ui.accent : "white"
                    }
                    MouseArea {
                        id: btnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.act(btn.modelData)
                    }
                }
            }
        }
    }
}
