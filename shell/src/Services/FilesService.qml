pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import Quickshell.Io
import qs.Services
import "FilesDiff.js" as FilesDiff

// The file browser's backend (DCommon FileBrowser through Host.files): it was the dms
// daemon's files service. Now each listing is one `find` run, sorted, filtered and paged
// here. A folder on screen is watched (inotify, through files-op watch): what changes in
// it is read again and sent as a batch the view applies in place, keeping its scroll and
// selection. Without files-op, a listing is re-read when the browser regains focus.
// Images are their own thumbnails; PDFs and videos get theirs from files-op.
Singleton {
    id: root
    readonly property var log: Log.scoped("FilesService")

    readonly property bool connected: true
    readonly property var capabilities: ({
            "mkdir": true,
            "rename": true,
            "trash": true
        })
    property var userDirs: [
        {
            "key": "home",
            "name": "Home",
            "path": Quickshell.env("HOME") || "/",
            "iconName": "user-home"
        }
    ]
    property int refCount: 0
    property var _watches: ({})
    property int _nextWatch: 1
    property int _watchCount: 0

    // files-op: the file browser's helper. ARCHELON_FILES_OP names another (a checkout's).
    readonly property string opPath: Quickshell.env("ARCHELON_FILES_OP") || "/usr/local/lib/archelon/files-op"
    property bool opAvailable: false
    readonly property var _thumbExts: ["pdf", "mp4", "mkv", "webm", "mov", "avi", "m4v", "wmv", "flv", "mpg", "mpeg", "ogv"]

    Process {
        id: watcher

        command: [root.opPath, "watch"]
        stdinEnabled: true
        running: root.opAvailable && root._watchCount > 0
        // Paths go both ways as JSON strings, one per line: a name may hold a newline. A
        // folder it can't watch (inotify's limit, 1024 at once) comes back as
        // {"error", "path"}: that folder is re-read on focus instead.
        stdout: SplitParser {
            onRead: line => {
                let msg;
                try {
                    msg = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (typeof msg === "string")
                    root._folderChanged(msg);
                else if (msg && typeof msg.path === "string" && msg.error)
                    root._folderUnwatched(msg.path, String(msg.error));
            }
        }
        onRunningChanged: {
            if (!running)
                return;
            // A restarted watcher knows nothing: tell it every folder on screen again.
            const seen = {};
            for (const id in root._watches) {
                const p = root._watches[id].path;
                if (seen[p] || root.isVirtual(p))
                    continue;
                seen[p] = true;
                watcher.write("add " + JSON.stringify(p) + "\n");
            }
        }
    }

    function _follow(path) {
        if (watcher.running && !isVirtual(path))
            watcher.write("add " + JSON.stringify(path) + "\n");
    }

    function _unfollow(path) {
        for (const id in _watches) {
            if (_watches[id].path === path)
                return;
        }
        if (watcher.running)
            watcher.write("del " + JSON.stringify(path) + "\n");
    }

    function _folderUnwatched(path, error) {
        console.warn("files: can't watch " + JSON.stringify(path) + " (" + error + "), it's re-read on focus");
        for (const id in _watches) {
            if (_watches[id].path === path)
                root.watchEvent({
                    "watchId": id,
                    "kind": "unwatched"
                });
        }
    }

    function _folderChanged(path) {
        for (const id in _watches) {
            const w = _watches[id];
            if (w.path !== path)
                continue;
            _list(path, (entries, code) => {
                const current = _watches[id];
                if (!current)
                    return;
                if (code) {
                    current.seq++;
                    root.watchEvent({
                        "watchId": id,
                        "kind": "gone",
                        "seq": current.seq
                    });
                    return;
                }
                current.entries = entries;
                const v = _view(entries, current.options);
                const d = current.paged ? null : FilesDiff.diff(current.shown, v.shown);
                current.shown = v.shown;
                if (d && d.empty && v.hidden === current.hidden)
                    return;
                current.hidden = v.hidden;
                current.seq++;
                root.watchEvent(d ? {
                    "watchId": id,
                    "kind": "batch",
                    "seq": current.seq,
                    "hidden": v.hidden,
                    "removed": d.removed,
                    "changed": d.changed,
                    "added": d.added,
                    "addedAt": d.addedAt
                } : {
                    "watchId": id,
                    "kind": "resync",
                    "seq": current.seq
                });
            });
        }
    }

    signal watchEvent(var data)

    function addRef() {
        refCount++;
    }

    function removeRef() {
        refCount = Math.max(0, refCount - 1);
    }

    Component.onCompleted: {
        refreshUserDirs();
        Proc.runCommand(null, ["test", "-x", opPath], (output, code) => root.opAvailable = code === 0, 0);
    }

    // find's record per entry: type, target type, size, mtime, ctime, mode, owner, name,
    // ended by a NUL. _escape turns each record into one line: a backslash or a newline in
    // a name becomes \\ or \n (a name may hold either; _entry(line, dir, true) undoes it).
    readonly property string _format: "%y\\t%Y\\t%s\\t%T@\\t%C@\\t%m\\t%u\\t%f\\0"
    readonly property string _escape: "sed -z 's/\\\\/\\\\\\\\/g; s/\\n/\\\\n/g' | tr '\\0' '\\n'"

    function _errorFor(output) {
        const m = /^@@(E[A-Z]+)/.exec(output || "");
        return m ? m[1] : "";
    }

    function _fail(code) {
        const messages = {
            "ENOENT": "No such file or directory",
            "EACCES": "Permission denied",
            "EEXIST": "File exists",
            "ENOTDIR": "Not a directory",
            "EIO": "Input/output error"
        };
        return {
            "error": messages[code] || code,
            "code": code
        };
    }

    function refreshUserDirs() {
        const script = 'c="${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs"; [ -r "$c" ] && . "$c"; printf "home\\t%s\\n" "$HOME";' + ' for k in DESKTOP DOCUMENTS DOWNLOAD MUSIC PICTURES VIDEOS; do eval "d=\\${XDG_${k}_DIR:-}"; [ -n "$d" ] && [ -d "$d" ] && [ "$d" != "$HOME" ] && printf "%s\\t%s\\n" "$k" "$d"; done';
        Proc.runCommand("files-userdirs", ["sh", "-c", script], (output, exitCode) => {
            const icons = {
                "home": "user-home",
                "DESKTOP": "user-desktop",
                "DOCUMENTS": "folder-documents",
                "DOWNLOAD": "folder-download",
                "MUSIC": "folder-music",
                "PICTURES": "folder-pictures",
                "VIDEOS": "folder-videos"
            };
            const dirs = [];
            for (const line of (output || "").split("\n")) {
                const i = line.indexOf("\t");
                if (i < 0)
                    continue;
                const key = line.substring(0, i);
                const path = line.substring(i + 1);
                dirs.push({
                    "key": key === "home" ? "home" : key.toLowerCase(),
                    "name": key === "home" ? "Home" : path.split("/").pop(),
                    "path": path,
                    "iconName": icons[key] || "folder"
                });
            }
            if (dirs.length > 0)
                root.userDirs = dirs;
        });
    }

    readonly property var _mimeByExt: ({
            "png": "image/png",
            "jpg": "image/jpeg",
            "jpeg": "image/jpeg",
            "gif": "image/gif",
            "webp": "image/webp",
            "bmp": "image/bmp",
            "svg": "image/svg+xml",
            "avif": "image/avif",
            "jxl": "image/jxl",
            "heif": "image/heif",
            "heic": "image/heic",
            "tif": "image/tiff",
            "tiff": "image/tiff",
            "ico": "image/x-icon",
            "mp4": "video/mp4",
            "mkv": "video/x-matroska",
            "webm": "video/webm",
            "mov": "video/quicktime",
            "avi": "video/x-msvideo",
            "mp3": "audio/mpeg",
            "flac": "audio/flac",
            "ogg": "audio/ogg",
            "opus": "audio/opus",
            "wav": "audio/x-wav",
            "m4a": "audio/mp4",
            "pdf": "application/pdf",
            "zip": "application/zip",
            "tar": "application/x-tar",
            "gz": "application/gzip",
            "xz": "application/x-xz",
            "zst": "application/zstd",
            "7z": "application/x-7z-compressed",
            "json": "application/json",
            "xml": "application/xml",
            "html": "text/html",
            "htm": "text/html",
            "css": "text/css",
            "js": "text/javascript",
            "md": "text/markdown",
            "txt": "text/plain",
            "log": "text/plain",
            "conf": "text/plain",
            "ini": "text/plain",
            "toml": "text/plain",
            "yaml": "text/plain",
            "yml": "text/plain",
            "sh": "application/x-shellscript",
            "py": "text/x-python",
            "lua": "text/x-lua",
            "qml": "text/x-qml",
            "c": "text/x-c",
            "h": "text/x-c",
            "cpp": "text/x-c++",
            "rs": "text/x-rust",
            "go": "text/x-go",
            "ovpn": "application/x-openvpn-profile",
            "icc": "application/vnd.iccprofile",
            "icm": "application/vnd.iccprofile",
            "desktop": "application/x-desktop",
            "iso": "application/x-cd-image",
            "deb": "application/vnd.debian.binary-package",
            "doc": "application/msword",
            "docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
            "odt": "application/vnd.oasis.opendocument.text",
            "ods": "application/vnd.oasis.opendocument.spreadsheet",
            "xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            "ttf": "font/ttf",
            "otf": "font/otf"
        })

    function _entry(line, dir, escaped) {
        const f = line.split("\t");
        if (f.length < 8)
            return null;
        const joined = f.slice(7).join("\t");
        const name = escaped ? joined.replace(/\\(.)/g, (m, c) => c === "n" ? "\n" : c) : joined;
        if (name === "" || name === "." || name === "..")
            return null;
        const isSymlink = f[0] === "l";
        const type = isSymlink ? f[1] : f[0];
        const isDir = type === "d";
        const dot = name.lastIndexOf(".");
        const extension = !isDir && dot > 0 ? name.substring(dot + 1).toLowerCase() : "";
        const mime = isDir ? "inode/directory" : (_mimeByExt[extension] || (type === "f" ? "application/octet-stream" : "inode/" + type));
        const base = dir === "/" ? "" : dir.replace(/\/+$/, "");
        return {
            "name": name,
            "displayName": name,
            "path": dir === "" ? name : base + "/" + name,
            "isDir": isDir,
            "isSymlink": isSymlink,
            "symlinkBroken": isSymlink && (f[1] === "N" || f[1] === "L"),
            "size": isDir ? -1 : Number(f[2]) || 0,
            "mtimeMs": Math.round(Number(f[3]) * 1000) || 0,
            "ctimeMs": Math.round(Number(f[4]) * 1000) || 0,
            "mode": f[5] || "",
            "owner": f[6] || "",
            "extension": extension,
            "mime": mime,
            "iconName": isDir ? "inode-directory" : mime.replace("/", "-"),
            "hidden": name.startsWith("."),
            "untrusted": false,
            "unreadable": false,
            "thumbnailable": mime.startsWith("image/") || (opAvailable && _thumbExts.includes(extension)),
            "thumbnail": "",
            "childCount": -1
        };
    }

    function _globRegex(pattern) {
        const re = String(pattern).replace(/[.+^${}()|[\]\\]/g, "\\$&").replace(/\*/g, ".*").replace(/\?/g, ".");
        return new RegExp("^" + re + "$", "i");
    }

    // Places that aren't one folder, listed by files-op: "recent:" (files you opened lately)
    // and "search:<folder>?<text>" (names containing the text, in every subfolder). The
    // Trash's folder is listed as a folder, with where each item came from and when.
    readonly property string trashFiles: (Quickshell.env("XDG_DATA_HOME") || ((Quickshell.env("HOME") || "") + "/.local/share")) + "/Trash/files"

    function isVirtual(path) {
        return path.startsWith("recent:") || path.startsWith("search:");
    }

    function searchPath(dir, text) {
        return "search:" + encodeURIComponent(dir) + "?" + encodeURIComponent(text);
    }

    function parseSearch(path) {
        if (!path.startsWith("search:"))
            return null;
        const rest = path.substring(7);
        const q = rest.indexOf("?");
        return {
            "dir": decodeURIComponent(q < 0 ? rest : rest.substring(0, q)),
            "text": q < 0 ? "" : decodeURIComponent(rest.substring(q + 1))
        };
    }

    function _fromJson(j) {
        const slash = j.path.lastIndexOf("/");
        const e = _entry([j.isDir ? "d" : (j.isSymlink ? "l" : "f"), j.isDir ? "d" : "f", j.size || 0, (j.mtimeMs || 0) / 1000, (j.mtimeMs || 0) / 1000, j.mode || "", "", j.name].join("\t"), slash > 0 ? j.path.substring(0, slash) : "/");
        if (!e)
            return null;
        e.path = j.path;
        if (j.usedMs)
            e.usedMs = j.usedMs;
        return e;
    }

    function _lastResult(output) {
        const lines = (output || "").trim().split("\n");
        try {
            return JSON.parse(lines[lines.length - 1]).result || null;
        } catch (e) {
            return null;
        }
    }

    function _listVirtual(path, callback) {
        const search = parseSearch(path);
        const command = search ? [opPath, "search", search.dir, search.text] : [opPath, "recent"];
        Proc.runCommand(null, command, (output, code) => {
            const entries = [];
            if (search) {
                for (const line of (output || "").split("\n")) {
                    if (!line.startsWith('{"found"'))
                        continue;
                    try {
                        for (const j of JSON.parse(line).found) {
                            const e = _fromJson(j);
                            if (e)
                                entries.push(e);
                        }
                    } catch (err) {}
                }
            } else {
                for (const j of (_lastResult(output)?.items || [])) {
                    const e = _fromJson(j);
                    if (e)
                        entries.push(e);
                }
            }
            callback(entries, "");
        }, 0, 120000);
    }

    function _annotateTrash(entries, callback) {
        Proc.runCommand(null, [opPath, "trash-info"], (output, code) => {
            const byName = {};
            for (const item of (_lastResult(output)?.items || []))
                byName[item.name] = item;
            for (const e of entries) {
                const info = byName[e.name];
                if (!info)
                    continue;
                e.originalPath = info.original;
                e.deletedMs = info.deleted ? (Date.parse(info.deleted) || 0) : 0;
            }
            callback(entries, "");
        }, 0);
    }

    function _list(path, callback) {
        if (isVirtual(path)) {
            if (!opAvailable) {
                callback(null, "ENOENT");
                return;
            }
            _listVirtual(path, callback);
            return;
        }
        if (path === trashFiles && opAvailable) {
            _listFolder(path, (entries, code) => code ? callback(entries, code) : _annotateTrash(entries, callback));
            return;
        }
        _listFolder(path, callback);
    }

    function _listFolder(path, callback) {
        const script = 'cd -- "$1" 2>/dev/null || { if [ -e "$1" ]; then [ -d "$1" ] && echo @@EACCES || echo @@ENOTDIR; else echo @@ENOENT; fi; exit 0; }; find . -mindepth 1 -maxdepth 1 -printf "$2" 2>/dev/null | ' + _escape + '; exit 0';
        Proc.runCommand(null, ["sh", "-c", script, "files", path, _format], (output, exitCode) => {
            const code = _errorFor(output);
            if (code) {
                callback(null, code);
                return;
            }
            const entries = [];
            for (const line of (output || "").split("\n")) {
                const e = line ? _entry(line, path, true) : null;
                if (e)
                    entries.push(e);
            }
            callback(entries, "");
        }, 0, 30000);
    }

    function _view(all, options) {
        const opts = options || {};
        const includeHidden = opts.includeHidden === true;
        const filters = (opts.filters || []).filter(p => p && p !== "*");
        const regexes = filters.map(_globRegex);
        let hidden = 0;
        const shown = [];
        for (const e of all) {
            if (e.hidden && !includeHidden) {
                hidden++;
                continue;
            }
            if (!e.isDir && regexes.length > 0 && !regexes.some(r => r.test(e.name)))
                continue;
            shown.push(e);
        }
        const key = opts.sortKey || "name";
        const desc = opts.sortDesc === true;
        const dirsFirst = opts.dirsFirst !== false;
        const byName = (a, b) => a.name.localeCompare(b.name, undefined, {
                numeric: true,
                sensitivity: "base"
            });
        shown.sort((a, b) => {
            if (dirsFirst && a.isDir !== b.isDir)
                return a.isDir ? -1 : 1;
            if (opts.hiddenLast && a.hidden !== b.hidden)
                return a.hidden ? 1 : -1;
            let c = 0;
            if (key === "size")
                c = a.size - b.size;
            else if (key === "mtime")
                c = a.mtimeMs - b.mtimeMs;
            else if (key === "type")
                c = a.extension.localeCompare(b.extension);
            else if (key === "deleted")
                c = (a.deletedMs || 0) - (b.deletedMs || 0);
            else if (key === "used")
                c = (a.usedMs || 0) - (b.usedMs || 0);
            if (c === 0)
                c = byName(a, b);
            return desc ? -c : c;
        });
        return {
            "shown": shown,
            "hidden": hidden
        };
    }

    function _page(all, options, w) {
        const v = _view(all, options);
        if (w) {
            w.options = options || {};
            w.shown = v.shown;
            w.hidden = v.hidden;
        }
        const paged = (options && options.limit) && v.shown.length > (parseInt((options && options.cursor) || "0", 10) || 0) + options.limit;
        if (w)
            w.paged = !!paged;
        const start = parseInt((options && options.cursor) || "0", 10) || 0;
        const limit = (options && options.limit) || v.shown.length;
        const end = Math.min(v.shown.length, start + limit);
        return {
            "entries": v.shown.slice(start, end),
            "total": v.shown.length,
            "hidden": v.hidden,
            "cursor": end < v.shown.length ? String(end) : "",
            "seq": w ? w.seq : 0
        };
    }

    function watch(path, options, callback) {
        _list(path, (entries, code) => {
            if (!callback)
                return;
            if (code) {
                callback(_fail(code));
                return;
            }
            const id = "w" + (_nextWatch++);
            const w = {
                "path": path,
                "entries": entries,
                "seq": 0
            };
            _watches[id] = w;
            _watchCount++;
            _follow(path);
            callback(Object.assign({
                "watchId": id,
                "watching": watcher.running,
                "pollOnFocus": !watcher.running
            }, _page(entries, options, w)));
        });
    }

    // A first page re-reads the folder; later pages page the listing already read.
    function page(watchId, options, callback) {
        const w = _watches[watchId];
        if (!w) {
            if (callback)
                callback(_fail("ENOENT"));
            return;
        }
        const fresh = !(options && options.cursor);
        if (!fresh) {
            if (callback)
                callback(_page(w.entries, options, w));
            return;
        }
        _list(w.path, (entries, code) => {
            if (code) {
                w.seq++;
                root.watchEvent({
                    "watchId": watchId,
                    "kind": "gone",
                    "seq": w.seq
                });
                if (callback)
                    callback(_fail(code));
                return;
            }
            w.entries = entries;
            if (callback)
                callback(_page(entries, options, w));
        });
    }

    function unwatch(watchId) {
        const w = watchId ? _watches[watchId] : null;
        if (!w)
            return;
        delete _watches[watchId];
        _watchCount = Math.max(0, _watchCount - 1);
        _unfollow(w.path);
    }

    function stat(path, callback) {
        const script = '[ -e "$1" ] || [ -L "$1" ] || { echo @@ENOENT; exit 0; }; { find "$1" -maxdepth 0 -printf "$2" 2>/dev/null || printf "@@EACCES\\0"; } | ' + _escape;
        Proc.runCommand(null, ["sh", "-c", script, "files", path, _format], (output, exitCode) => {
            const code = _errorFor(output);
            if (code) {
                callback(_fail(code));
                return;
            }
            const line = (output || "").split("\n")[0] || "";
            const slash = path.replace(/\/+$/, "").lastIndexOf("/");
            const dir = slash > 0 ? path.substring(0, slash) : "/";
            const e = _entry(line, dir, true);
            if (!e) {
                callback(_fail("EIO"));
                return;
            }
            e.path = path;
            callback({
                "entry": e
            });
        });
    }

    function count(paths, includeHidden, callback) {
        const script = 'h=$1; shift; for p; do if [ -d "$p" ] && [ -r "$p" ] && [ -x "$p" ]; then if [ "$h" = 1 ]; then n=$(find "$p" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l); else n=$(find "$p" -mindepth 1 -maxdepth 1 ! -name ".*" 2>/dev/null | wc -l); fi; printf "%s\\t%s\\n" "$n" "$p"; else printf "E\\t%s\\n" "$p"; fi; done';
        Proc.runCommand(null, ["sh", "-c", script, "files", includeHidden ? "1" : "0"].concat(paths), (output, exitCode) => {
            const counts = {};
            for (const line of (output || "").split("\n")) {
                const i = line.indexOf("\t");
                if (i < 0)
                    continue;
                const n = line.substring(0, i);
                counts[line.substring(i + 1)] = n === "E" ? {
                    "code": "EACCES"
                } : {
                    "count": Number(n) || 0
                };
            }
            callback({
                "counts": counts
            });
        });
    }

    function thumbnails(paths, size, watchId, callback) {
        const results = [];
        const made = [];
        for (const path of paths || []) {
            const dot = path.lastIndexOf(".");
            const ext = dot > 0 ? path.substring(dot + 1).toLowerCase() : "";
            if ((_mimeByExt[ext] || "").startsWith("image/"))
                results.push({
                    "path": path,
                    "thumbnail": path
                });
            else if (opAvailable && _thumbExts.includes(ext))
                made.push(path);
        }
        if (made.length === 0) {
            callback({
                "results": results
            });
            return;
        }
        // PDFs and videos: files-op makes them (in the shared thumbnail cache), a few at a time.
        Proc.runCommand(null, [opPath, "thumb", size === "large" ? "256" : "128"].concat(made), (output, code) => {
            const lines = (output || "").trim().split("\n");
            try {
                const r = JSON.parse(lines[lines.length - 1]).result;
                callback({
                    "results": results.concat(r.results || [])
                });
            } catch (e) {
                callback({
                    "results": results
                });
            }
        }, 0, 60000);
    }

    function mkdir(path, callback) {
        Proc.runCommand(null, ["sh", "-c", '[ -e "$1" ] && exit 3; mkdir -- "$1" 2>/dev/null || exit 4', "files", path], (output, exitCode) => {
            if (!callback)
                return;
            callback(exitCode === 0 ? {
                "path": path
            } : _fail(exitCode === 3 ? "EEXIST" : "EACCES"));
        });
    }

    function rename(path, name, callback) {
        const slash = path.replace(/\/+$/, "").lastIndexOf("/");
        const target = (slash > 0 ? path.substring(0, slash) : "") + "/" + name;
        Proc.runCommand(null, ["sh", "-c", '[ -e "$2" ] && exit 3; mv -n -- "$1" "$2" 2>/dev/null || exit 4', "files", path, target], (output, exitCode) => {
            if (!callback)
                return;
            callback(exitCode === 0 ? {
                "path": target
            } : _fail(exitCode === 3 ? "EEXIST" : "EACCES"));
        });
    }

    function trash(paths, callback) {
        const script = 'for p; do gio trash -- "$p" 2>/dev/null || printf "%s\\n" "$p"; done';
        Proc.runCommand(null, ["sh", "-c", script, "files"].concat(paths), (output, exitCode) => {
            const failed = (output || "").split("\n").filter(l => l).map(p => ({
                        "path": p,
                        "code": "EACCES",
                        "error": "Couldn't move to the trash"
                    }));
            if (callback)
                callback({
                    "failed": failed
                });
        });
    }
}
