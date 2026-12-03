pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.DCommon.FileBrowser as FB

// Archelon Files' state shared by its windows: the clipboard, what's running (copies,
// moves, the trash), undo, bookmarks, drives and the trash's state. The work itself is
// files-op's (system/usr/local/lib/archelon/files-op), in its own process.
Singleton {
    id: root

    readonly property string opPath: FilesService.opPath
    readonly property string home: Quickshell.env("HOME") || "/"
    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || (home + "/.config")
    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (home + "/.local/state")
    readonly property string trashFiles: FilesService.trashFiles
    readonly property string recentPath: "recent:"

    // -------------------------------------------------------------- the view's settings
    // FileBrowserSettings keeps them in Host.cache: here, Files' own file (not the shell's
    // cache, which the shell writes too).
    property var fileBrowserSettings: ({})
    property var windowState: ({})

    function saveCache() {
        saveTimer.restart();
    }

    function saveWindowState(patch) {
        windowState = Object.assign({}, windowState, patch);
        saveTimer.restart();
    }

    FileView {
        id: stateFile

        path: root.stateHome + "/archelon/files.json"
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                const j = JSON.parse(text());
                root.fileBrowserSettings = j.fileBrowserSettings || {};
                root.windowState = j.window || {};
            } catch (e) {}
        }
    }

    Timer {
        id: saveTimer

        interval: 400
        onTriggered: {
            Quickshell.execDetached(["mkdir", "-p", root.stateHome + "/archelon"]);
            stateFile.setText(JSON.stringify({
                "fileBrowserSettings": root.fileBrowserSettings,
                "window": root.windowState
            }, null, 1));
        }
    }

    // -------------------------------------------------------------- the clipboard
    // Cut and copy go on the system clipboard as a list of files (text/uri-list), so other
    // apps can paste them; whether it was a cut is remembered here.
    property string clipMode: ""        // "copy" or "cut"
    property var clipPaths: []
    readonly property var cutSet: {
        const set = {};
        if (clipMode === "cut")
            for (const p of clipPaths)
                set[p] = true;
        return set;
    }

    function uriList(paths) {
        return paths.map(p => FB.FilePaths.toFileUrl(p)).join("\r\n") + "\r\n";
    }

    function setClipboard(mode, paths) {
        if (paths.length === 0)
            return;
        clipMode = mode;
        clipPaths = paths.slice();
        Proc.runCommand(null, ["sh", "-c", 'printf "%s" "$1" | wl-copy --type text/uri-list', "clip", uriList(paths)], () => {}, 0);
        toast(mode === "cut" ? (paths.length === 1 ? I18n.tr("Cut “%1”").arg(FB.FilePaths.baseName(paths[0])) : I18n.tr("Cut %1 items").arg(paths.length)) : (paths.length === 1 ? I18n.tr("Copied “%1”").arg(FB.FilePaths.baseName(paths[0])) : I18n.tr("Copied %1 items").arg(paths.length)));
    }

    // What's on the clipboard now: files another app copied count too.
    function readClipboard(callback) {
        const script = 't=$(wl-paste --list-types 2>/dev/null); case "$t" in *x-special/gnome-copied-files*) echo G; wl-paste --no-newline --type x-special/gnome-copied-files ;; *text/uri-list*) echo U; wl-paste --no-newline --type text/uri-list ;; esac';
        Proc.runCommand(null, ["sh", "-c", script], output => {
            const lines = (output || "").split(/\r?\n/);
            const kind = lines.shift();
            let mode = "copy";
            if (kind === "G" && (lines[0] === "cut" || lines[0] === "copy"))
                mode = lines.shift();
            const paths = lines.filter(l => l.startsWith("file://")).map(l => FB.FilePaths.fromUrl(l)).filter(p => p !== "");
            if (paths.length > 0 && clipPaths.length === paths.length && paths.every((p, i) => p === clipPaths[i]))
                mode = clipMode || mode;
            callback(mode, paths);
        }, 0);
    }

    function paste(dest) {
        readClipboard((mode, paths) => {
            if (paths.length === 0) {
                toast(I18n.tr("Nothing to paste"));
                return;
            }
            transfer(mode === "cut" ? "move" : "copy", dest, paths);
            if (mode === "cut") {
                clipMode = "";
                clipPaths = [];
            }
        });
    }

    // -------------------------------------------------------------- operations
    property var operations: []
    property var undoStack: []
    property var conflictOp: null
    readonly property var running: operations.filter(op => op.running)

    signal toastRequested(string text, bool canUndo)
    signal newWindowRequested(string path)

    // A quick question for files-op (du, apps...): its result object, or null.
    function query(kind, args, callback) {
        Proc.runCommand(null, [opPath, kind].concat(args), output => callback(FilesService._lastResult(output)), 0);
    }

    function toast(text, canUndo) {
        toastRequested(text, canUndo === true);
    }

    Component {
        id: opComponent

        FilesOperation {}
    }

    function run(kind, args, label, onResult) {
        const op = opComponent.createObject(root, {
            "kind": kind,
            "args": args,
            "label": label,
            "opPath": root.opPath
        });
        op.conflictChanged.connect(() => {
            if (op.conflict)
                root.conflictOp = op;
            else if (root.conflictOp === op)
                root.conflictOp = null;
        });
        op.finished.connect(result => {
            if (onResult)
                onResult(result || {});
            const errors = (result && result.errors) || [];
            if (errors.length > 0 && !(result && result.cancelled))
                root.toast(errors.length === 1 ? (FB.FilePaths.baseName(errors[0].path) + ": " + errors[0].error) : I18n.tr("%1 items couldn't be handled").arg(errors.length));
            Qt.callLater(() => {
                root.operations = root.operations.filter(o => o !== op);
                op.destroy(2000);
            });
        });
        operations = operations.concat([op]);
        op.start();
        return op;
    }

    function pushUndo(label, action) {
        undoStack = undoStack.concat([{
                "label": label,
                "action": action
            }]).slice(-50);
    }

    function undo() {
        if (undoStack.length === 0) {
            toast(I18n.tr("Nothing to undo"));
            return;
        }
        const last = undoStack[undoStack.length - 1];
        undoStack = undoStack.slice(0, -1);
        last.action();
        toast(I18n.tr("Undone: %1").arg(last.label));
    }

    function count(paths) {
        return paths.length === 1 ? "“" + FB.FilePaths.baseName(paths[0]) + "”" : I18n.tr("%1 items").arg(paths.length);
    }

    function transfer(kind, dest, paths) {
        paths = paths.filter(p => p !== dest);
        if (paths.length === 0 || dest === "")
            return;
        const what = count(paths);
        const label = kind === "move" ? I18n.tr("Moving %1").arg(what) : I18n.tr("Copying %1").arg(what);
        run(kind, [dest].concat(paths), label, result => {
            const moved = result.moved || [];
            const created = result.created || [];
            if (kind === "move" && moved.length > 0) {
                const back = [];
                for (const pair of moved)
                    back.push(pair[1], pair[0]);
                pushUndo(I18n.tr("Move %1").arg(count(moved.map(p => p[0]))), () => run("put", back, I18n.tr("Moving back")));
                toast(I18n.tr("Moved %1").arg(count(moved.map(p => p[0]))), true);
            } else if (kind === "copy" && created.length > 0) {
                pushUndo(I18n.tr("Copy %1").arg(count(created)), () => trash(created, true));
                toast(I18n.tr("Copied %1").arg(count(created)), true);
            }
        });
    }

    function trash(paths, quiet) {
        if (paths.length === 0)
            return;
        run("trash", paths, I18n.tr("Moving %1 to the Trash").arg(count(paths)), result => {
            const names = (result.trashed || []).filter(t => t[1]).map(t => t[1]);
            const done = (result.trashed || []).map(t => t[0]);
            if (names.length > 0)
                pushUndo(I18n.tr("Trash %1").arg(count(done)), () => restore(names));
            if (!quiet && done.length > 0)
                toast(I18n.tr("%1 moved to the Trash").arg(count(done)), names.length > 0);
            refreshTrash();
        });
    }

    function restore(names) {
        run("restore", names, I18n.tr("Restoring %1").arg(count(names)), result => {
            const back = result.restored || [];
            if (back.length > 0)
                toast(I18n.tr("Restored %1").arg(count(back.map(r => r[1]))));
            refreshTrash();
        });
    }

    function deleteForever(paths) {
        run("delete", paths, I18n.tr("Deleting %1").arg(count(paths)), result => {
            const gone = result.deleted || [];
            if (gone.length > 0)
                toast(I18n.tr("Deleted %1").arg(count(gone)));
            refreshTrash();
        });
    }

    function emptyTrash() {
        run("empty-trash", [], I18n.tr("Emptying the Trash"), () => {
            toast(I18n.tr("Trash emptied"));
            refreshTrash();
        });
    }

    function rename(path, name, done) {
        FilesService.rename(path, name, result => {
            if (result.error) {
                toast(FB.FileFormat.operationError(result.code, result.error));
                return;
            }
            pushUndo(I18n.tr("Rename to “%1”").arg(name), () => run("put", [result.path, path], I18n.tr("Renaming back")));
            if (done)
                done(result.path);
        });
    }

    function makeFolder(dir, name, done) {
        const target = FB.FilePaths.join(dir, name);
        FilesService.mkdir(target, result => {
            if (result.error) {
                toast(FB.FileFormat.operationError(result.code, result.error));
                return;
            }
            pushUndo(I18n.tr("New folder “%1”").arg(name), () => trash([target], true));
            if (done)
                done(target);
        });
    }

    function makeFile(dir, name, done) {
        const target = FB.FilePaths.join(dir, name);
        Proc.runCommand(null, ["sh", "-c", '[ -e "$1" ] && exit 3; : > "$1" 2>/dev/null || exit 4', "new", target], (output, code) => {
            if (code !== 0) {
                toast(FB.FileFormat.operationError(code === 3 ? "EEXIST" : "EACCES", ""));
                return;
            }
            pushUndo(I18n.tr("New file “%1”").arg(name), () => trash([target], true));
            if (done)
                done(target);
        }, 0);
    }

    function compress(paths, out) {
        run("compress", [out].concat(paths), I18n.tr("Compressing %1").arg(count(paths)), result => {
            const made = result.created || [];
            if (made.length > 0) {
                pushUndo(I18n.tr("Compress"), () => trash(made, true));
                toast(I18n.tr("Made %1").arg(count(made)), true);
            }
        });
    }

    function extract(paths) {
        run("extract", paths, I18n.tr("Extracting %1").arg(count(paths)), result => {
            const made = result.created || [];
            if (made.length > 0) {
                pushUndo(I18n.tr("Extract"), () => trash(made, true));
                toast(I18n.tr("Extracted to %1").arg(count(made)), true);
            }
        });
    }

    function isArchive(name) {
        return /\.(zip|7z|rar|tar|tgz|txz|tbz2|tar\.(gz|xz|zst|bz2)|iso|cpio|deb|rpm|xz|gz|zst|bz2)$/i.test(name);
    }

    // -------------------------------------------------------------- opening
    function open(paths) {
        for (const p of paths)
            Quickshell.execDetached(["gio", "open", p]);
    }

    function openWith(appId, paths) {
        Quickshell.execDetached([opPath, "open-with", appId].concat(paths));
    }

    function terminalHere(dir) {
        Quickshell.execDetached({
            "command": ["archelon-terminal"],
            "workingDirectory": dir
        });
    }

    function copyText(text) {
        Proc.runCommand(null, ["sh", "-c", 'printf "%s" "$1" | wl-copy', "copy", text], () => {}, 0);
        toast(I18n.tr("Copied"));
    }

    // -------------------------------------------------------------- bookmarks
    // GTK's list (~/.config/gtk-3.0/bookmarks), so they're the same in GTK apps' dialogs.
    property var bookmarks: []
    readonly property string bookmarksFile: configHome + "/gtk-3.0/bookmarks"

    FileView {
        id: bookmarksView

        path: root.bookmarksFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root._parseBookmarks(text())
        onLoadFailed: root.bookmarks = []
    }

    function _parseBookmarks(text) {
        const out = [];
        for (const line of (text || "").split("\n")) {
            const t = line.trim();
            if (!t.startsWith("file://"))
                continue;
            const space = t.indexOf(" ");
            const url = space < 0 ? t : t.substring(0, space);
            const path = FB.FilePaths.fromUrl(url);
            if (path === "")
                continue;
            out.push({
                "path": path,
                "name": space < 0 ? FB.FilePaths.baseName(path) : t.substring(space + 1)
            });
        }
        bookmarks = out;
    }

    function isBookmarked(path) {
        return bookmarks.some(b => b.path === path);
    }

    function _writeBookmarks(list) {
        bookmarks = list;
        const text = list.map(b => FB.FilePaths.toFileUrl(b.path) + (b.name !== FB.FilePaths.baseName(b.path) ? " " + b.name : "")).join("\n") + "\n";
        Quickshell.execDetached(["mkdir", "-p", configHome + "/gtk-3.0"]);
        bookmarksView.setText(text);
    }

    function addBookmark(path) {
        if (isBookmarked(path))
            return;
        _writeBookmarks(bookmarks.concat([{
                "path": path,
                "name": FB.FilePaths.baseName(path)
            }]));
        toast(I18n.tr("Added “%1” to the sidebar").arg(FB.FilePaths.baseName(path)));
    }

    function removeBookmark(path) {
        _writeBookmarks(bookmarks.filter(b => b.path !== path));
    }

    function renameBookmark(path, name) {
        _writeBookmarks(bookmarks.map(b => b.path === path ? {
                "path": b.path,
                "name": name || FB.FilePaths.baseName(b.path)
            } : b));
    }

    function moveBookmark(from, to) {
        const list = bookmarks.slice();
        const [item] = list.splice(from, 1);
        list.splice(to, 0, item);
        _writeBookmarks(list);
    }

    // -------------------------------------------------------------- drives and the trash
    property var devices: []
    property bool trashFull: false
    property int windowsOpen: 0

    function refreshDevices() {
        Proc.runCommand("files-devices", [opPath, "devices"], output => {
            const r = FilesService._lastResult(output);
            if (r)
                root.devices = r.devices || [];
        }, 0);
    }

    function refreshTrash() {
        Proc.runCommand("files-trash", ["sh", "-c", 'ls -A -- "$1" 2>/dev/null | head -n1', "trash", trashFiles], output => root.trashFull = (output || "").trim() !== "", 0);
    }

    function mount(device, then) {
        Proc.runCommand(null, ["udisksctl", "mount", "--no-user-interaction", "-b", device.device], (output, code) => {
            refreshDevices();
            const m = /at (.+?)\.?\s*$/m.exec(output || "");
            if (code !== 0 || !m) {
                toast(I18n.tr("Couldn't open %1").arg(device.label || device.device));
                return;
            }
            if (then)
                then(m[1].trim());
        }, 0, 30000);
    }

    function unmount(device, eject) {
        const script = 'udisksctl unmount --no-user-interaction -b "$1" || exit 1; [ "$2" = 1 ] && [ -n "$3" ] && udisksctl power-off --no-user-interaction -b "$3" 2>/dev/null; exit 0';
        Proc.runCommand(null, ["sh", "-c", script, "eject", device.device, eject ? "1" : "0", device.drive || ""], (output, code) => {
            refreshDevices();
            toast(code === 0 ? (eject ? I18n.tr("%1 can be removed").arg(device.label || device.device) : I18n.tr("%1 closed").arg(device.label || device.device)) : I18n.tr("%1 is in use").arg(device.label || device.device));
        }, 0, 30000);
    }

    Timer {
        interval: 4000
        repeat: true
        running: root.windowsOpen > 0
        triggeredOnStart: true
        onTriggered: {
            root.refreshDevices();
            root.refreshTrash();
        }
    }
}
