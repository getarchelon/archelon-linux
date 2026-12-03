// System › Printers: your printers and what each is printing. Click a printer for a test
// page, pausing it, its queue and removing it; "Add a printer" finds one nearby or by its
// address (parts/PrinterAdd.qml). Without a print service, one line installs CUPS and
// starts it (pkexec, in a terminal). CupsService through CUPS's own tools (Ref keeps
// it polling while this is shown): cupsAvailable, printerNames, getPrinterData,
// getPrinterStateTranslation, getPrinterStateReasonTranslation, getJobStateTranslation,
// printTestPage, pausePrinter, resumePrinter, acceptJobs, rejectJobs, deletePrinter,
// holdJob, restartJob, cancelJob, purgeJobs, printerClasses, getClasses, deleteClass, getState.
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import "parts"

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    property string openPrinter: ""
    property bool adding: false
    property string armed: ""            // "remove:<name>", "purge:<name>", "class:<name>": press again

    Ref { service: CupsService }
    Component.onCompleted: if (CupsService.cupsAvailable) { CupsService.getState(); CupsService.getClasses(); }

    function arm(what) {
        if (armed === what) { armed = ""; return true; }
        armed = what;
        disarm.restart();
        return false;
    }
    Timer { id: disarm; interval: 4000; onTriggered: list.armed = "" }

    // No print service.
    Line {
        visible: !CupsService.cupsAvailable
        ui: list.ui
        first: true
        icon: "print_disabled"
        title: "Printing is off"
        detail: "Installs the print service (CUPS) and starts it; you may need to log in again"
        buttons: [{ label: "Turn on", primary: true, key: "on" }]
        onPressed: Quickshell.execDetached(["archelon-terminal", "--title=Turn on printing", "--hold", "--", "sh", "-c",
            "pkexec sh -c 'pacman -S --needed --noconfirm cups cups-filters && systemctl enable --now cups.socket' && echo && echo 'Printing is on.'"])
    }

    // The printers.
    Repeater {
        model: CupsService.cupsAvailable ? CupsService.printerNames : []
        Column {
            id: printer
            required property string modelData
            required property int index
            readonly property var info: CupsService.printers[modelData] || ({})
            readonly property var jobs: info.jobs || []
            readonly property bool stopped: info.state === "stopped"
            readonly property bool open: list.openPrinter === modelData
            width: list.width

            Line {
                ui: list.ui
                first: printer.index === 0
                icon: printer.stopped ? "pause_circle" : "print"
                title: printer.info.info || printer.modelData
                detail: [printer.stopped ? "Paused" : CupsService.getPrinterStateTranslation(printer.info.state),
                         printer.jobs.length ? printer.jobs.length + (printer.jobs.length === 1 ? " job" : " jobs") : "",
                         printer.info.accepting === false ? "Refusing new jobs" : "",
                         printer.info.location || ""].filter(x => x).join(" · ")
                active: printer.open
                onClicked: list.openPrinter = printer.open ? "" : printer.modelData
            }
            // Actions.
            Item {
                visible: printer.open
                width: list.width
                height: actions.height + 16
                Flow {
                    id: actions
                    x: 54; y: 4
                    width: list.width - 72
                    spacing: 6
                    Pill { ui: list.ui; label: "Test page"; onClicked: CupsService.printTestPage(printer.modelData) }
                    Pill { ui: list.ui; label: printer.stopped ? "Resume" : "Pause"
                           onClicked: printer.stopped ? CupsService.resumePrinter(printer.modelData) : CupsService.pausePrinter(printer.modelData) }
                    Pill { ui: list.ui; label: printer.info.accepting === false ? "Accept jobs" : "Refuse jobs"
                           onClicked: printer.info.accepting === false ? CupsService.acceptJobs(printer.modelData) : CupsService.rejectJobs(printer.modelData) }
                    Pill { ui: list.ui; danger: true; label: list.armed === "remove:" + printer.modelData ? "Press again to remove" : "Remove"
                           onClicked: if (list.arm("remove:" + printer.modelData)) { list.openPrinter = ""; CupsService.deletePrinter(printer.modelData); } }
                }
            }
            // Details.
            Text {
                visible: printer.open
                x: 54
                width: list.width - 72
                bottomPadding: 10
                text: [printer.info.makeModel || "",
                       printer.info.stateReason && printer.info.stateReason !== "none" ? CupsService.getPrinterStateReasonTranslation(printer.info.stateReason) : "",
                       printer.info.uri || ""].filter(x => x).join("\n")
                wrapMode: Text.WrapAnywhere
                font.family: list.ui.font
                font.pixelSize: 12
                color: list.ui.muted
            }
            // The queue.
            Repeater {
                model: printer.open ? printer.jobs : []
                Line {
                    required property var modelData
                    ui: list.ui
                    height: 48
                    icon: "description"
                    title: ("Job " + modelData.id) + " · " + CupsService.getJobStateTranslation(modelData.state)
                    detail: Math.max(1, Math.round((modelData.size || 0) / 1024)) + " KB · " + new Date(modelData.timeCreated).toLocaleString(Qt.locale(), Locale.ShortFormat)
                    buttons: (modelData.state === "pending" ? [{ icon: "pause", key: "hold" }] : [])
                        .concat(["pending-held", "completed", "aborted"].includes(modelData.state) ? [{ icon: "replay", key: "retry" }] : [])
                        .concat([{ icon: "close", key: "cancel" }])
                    onPressed: key => {
                        if (key === "hold") CupsService.holdJob(modelData.id);
                        else if (key === "retry") CupsService.restartJob(modelData.id);
                        else CupsService.cancelJob(printer.modelData, modelData.id);
                    }
                }
            }
            Line {
                visible: printer.open && printer.jobs.length > 1
                ui: list.ui
                height: 48
                icon: "delete_sweep"
                title: list.armed === "purge:" + printer.modelData ? "Press again to cancel every job" : "Cancel every job"
                onClicked: if (list.arm("purge:" + printer.modelData)) CupsService.purgeJobs(printer.modelData)
            }
        }
    }
    Line {
        visible: CupsService.cupsAvailable && CupsService.printerNames.length === 0 && !list.adding
        ui: list.ui
        first: true
        icon: "print"
        title: "No printers yet"
    }

    // Printer groups (CUPS classes), only when there are some.
    Repeater {
        model: CupsService.cupsAvailable ? CupsService.printerClasses : []
        Line {
            required property var modelData
            ui: list.ui
            icon: "workspaces"
            title: modelData.name || "Group"
            detail: "Printer group · " + ((modelData.members || []).length) + " printers"
            buttons: [{ label: list.armed === "class:" + modelData.name ? "Press again" : "", icon: "delete", key: "remove" }]
            onPressed: if (list.arm("class:" + modelData.name)) CupsService.deleteClass(modelData.name)
        }
    }

    Line {
        visible: CupsService.cupsAvailable
        ui: list.ui
        icon: list.adding ? "expand_less" : "add"
        title: "Add a printer"
        onClicked: list.adding = !list.adding
    }
    Loader {
        active: list.adding && CupsService.cupsAvailable
        visible: active
        width: list.width
        sourceComponent: PrinterAdd {
            ui: list.ui
            onDone: list.adding = false
        }
    }
}
