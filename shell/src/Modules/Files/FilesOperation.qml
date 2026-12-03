pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io

// One job for files-op (a copy, a move, the trash...): its progress as it reports it, a
// clash waiting for an answer, and the result at the end.
Item {
    id: op

    property string kind: ""
    property var args: []
    property string label: ""
    property string opPath: ""

    property real done: 0
    property real total: 0
    property int files: 0
    property int totalFiles: 0
    property string current: ""
    property var conflict: null
    property var result: null
    property bool cancelled: false
    readonly property bool running: proc.running
    readonly property real fraction: total > 0 ? Math.min(1, done / total) : (totalFiles > 0 ? Math.min(1, files / totalFiles) : -1)
    readonly property double startedAt: Date.now()

    signal finished(var result)

    function start() {
        proc.running = true;
    }

    function cancel() {
        cancelled = true;
        if (conflict) {
            answer("cancel", false);
            return;
        }
        proc.signal(15);
    }

    function answer(choice, all) {
        conflict = null;
        proc.write(choice + (all ? " all" : "") + "\n");
    }

    function _line(line) {
        let msg;
        try {
            msg = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (msg.progress) {
            const p = msg.progress;
            if (p.done !== undefined)
                done = p.done;
            if (p.total !== undefined)
                total = p.total;
            if (p.files !== undefined)
                files = p.files;
            if (p.totalFiles !== undefined)
                totalFiles = p.totalFiles;
            current = p.current || current;
        } else if (msg.conflict) {
            conflict = msg.conflict;
        } else if (msg.result) {
            result = msg.result;
        }
    }

    Process {
        id: proc

        command: [op.opPath, op.kind].concat(op.args)
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => op._line(line)
        }
        onExited: (code, status) => {
            op.conflict = null;
            op.finished(op.result || {
                "errors": [{
                        "path": op.label,
                        "error": "files-op ended (" + code + ")",
                        "code": "EIO"
                    }],
                "cancelled": op.cancelled
            });
        }
    }
}
