// Apps › Default apps: which app opens links, folders, mail, documents and media. Each
// line shows the current one; click it to pick another. The everyday kinds are shown,
// the rest (calendar, maps, archives, office files) behind "More".
// DesktopService (getDefaultApp, getHandlersForMimeType, getAppsForMimeType,
// setDefaultAppForMimes; through the shell's backend), AppSearchService for apps by menu
// category, DesktopEntries for names. The terminal has no MIME type: it is the first
// line of ~/.config/xdg-terminals.list (xdg-terminal-exec), and SessionData.terminalOverride
// (what the shell starts for "run in a terminal").
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    // First MIME type: read; all of them: written.
    readonly property var kinds: [
        { id: "browser", label: "Web browser", icon: "public", menu: "WebBrowser", mimes: ["x-scheme-handler/https", "x-scheme-handler/http", "text/html", "application/xhtml+xml"] },
        { id: "files", label: "Files", icon: "folder", menu: "FileManager", mimes: ["inode/directory", "x-scheme-handler/file", "x-scheme-handler/sftp"] },
        { id: "terminal", label: "Terminal", icon: "terminal", menu: "TerminalEmulator", mimes: [] },
        { id: "mail", label: "Mail", icon: "mail", mimes: ["x-scheme-handler/mailto"] },
        { id: "text", label: "Text editor", icon: "edit_note", mimes: ["text/plain", "text/markdown", "application/x-zerosize", "text/x-c++src", "text/x-csrc", "text/x-python", "text/x-shellscript", "application/json"] },
        { id: "pdf", label: "PDF reader", icon: "picture_as_pdf", mimes: ["application/pdf", "application/x-ext-pdf", "application/x-bzpdf", "application/x-gzpdf", "application/vnd.comicbook-rar", "application/vnd.comicbook+zip"] },
        { id: "images", label: "Images", icon: "image", mimes: ["image/png", "image/jpeg", "image/gif", "image/bmp", "image/webp", "image/avif", "image/svg+xml", "image/tiff", "image/heic", "image/heif", "image/jxl"] },
        { id: "video", label: "Videos", icon: "movie", mimes: ["video/mp4", "video/x-matroska", "video/webm", "video/avi", "video/mpeg", "video/quicktime", "video/x-msvideo"] },
        { id: "music", label: "Music", icon: "music_note", mimes: ["audio/mpeg", "audio/x-flac", "audio/wav", "audio/ogg", "audio/aac", "audio/webm"] },
        { id: "calendar", label: "Calendar", icon: "calendar_month", more: true, mimes: ["text/calendar", "x-scheme-handler/calendar", "x-scheme-handler/webcal", "x-scheme-handler/webcals"] },
        { id: "maps", label: "Maps", icon: "map", more: true, mimes: ["x-scheme-handler/geo"] },
        { id: "archive", label: "Archives", icon: "folder_zip", more: true, mimes: ["application/zip", "application/x-tar", "application/x-7z-compressed", "application/x-rar", "application/gzip", "application/x-bzip2", "application/x-xz"] },
        { id: "word", label: "Documents", icon: "description", more: true, mimes: ["application/vnd.openxmlformats-officedocument.wordprocessingml.document", "application/msword", "application/vnd.oasis.opendocument.text", "application/rtf"] },
        { id: "sheet", label: "Spreadsheets", icon: "table_chart", more: true, mimes: ["application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", "application/vnd.ms-excel", "application/vnd.oasis.opendocument.spreadsheet", "text/csv"] },
        { id: "slides", label: "Presentations", icon: "slideshow", more: true, mimes: ["application/vnd.openxmlformats-officedocument.presentationml.presentation", "application/vnd.ms-powerpoint", "application/vnd.oasis.opendocument.presentation"] }
    ]
    readonly property string chooser: "dms-open"     // the shell's "ask each time" picker
    readonly property string tag: "archelon-defaults:"
    property var current: ({})       // kind id -> bare desktop id
    property var choices: ({})       // kind id -> [{ id, name }]
    property string openKind: ""
    property bool more: false

    function bare(id) { return String(id || "").replace(/\.desktop$/, ""); }
    function entry(id) { const b = bare(id); return DesktopEntries.byId(b) || DesktopEntries.heuristicLookup(id) || DesktopEntries.heuristicLookup(b); }
    function nameOf(id) {
        if (bare(id) === chooser) return "Ask each time";
        const e = entry(id);
        return (e && e.name) || bare(id);
    }
    function put(prop, kind, value) { const m = Object.assign({}, list[prop]); m[kind] = value; list[prop] = m; }
    function addChoices(kind, ids) {
        const have = choices[kind] || [];
        const known = new Set(have.map(c => c.id));
        const extra = ids.map(bare).filter(id => id && !known.has(id)).map(id => ({ id: id, name: nameOf(id) }));
        if (extra.length)
            put("choices", kind, have.concat(extra));
    }
    function menuApps(category) {
        return (AppSearchService.getVisibleApplications() || []).filter(a => (a.categories || []).includes(category))
            .map(a => a.id || "").filter(id => id);
    }
    function choose(kind, id) {
        const k = kinds.find(x => x.id === kind);
        if (kind === "terminal") {
            setTerminal(id);
        } else {
            DesktopService.setDefaultAppForMimes(k.mimes, id, tag + kind);
        }
        put("current", kind, bare(id));
        openKind = "";
    }
    function setTerminal(id) {
        const file = bare(id) + ".desktop";
        const rest = terminals.text().split("\n").map(l => l.trim()).filter(l => l && l !== file);
        terminals.setText([file].concat(rest).join("\n") + "\n");
        const e = entry(id);
        const cmd = e && e.command && e.command.length ? String(e.command[0]).split("/").pop() : "";
        if (!cmd)
            return;
        // Ghostty (or foot, if you installed it): archelon-terminal's choice
        // (~/.config/archelon/terminal), which Super + Return and every "run in a terminal"
        // use. Another terminal: the shell starts that one for terminal apps.
        const own = cmd === "foot" || cmd === "ghostty";
        SessionData.set("terminalOverride", own ? "" : cmd);
        if (own)
            Quickshell.execDetached(["sh", "-c", 'd="${XDG_CONFIG_HOME:-$HOME/.config}/archelon"; mkdir -p "$d" && printf "%s\\n" "$1" > "$d/terminal"', "sh", cmd]);
    }

    Component.onCompleted: {
        for (const k of kinds) {
            if (k.menu)
                addChoices(k.id, menuApps(k.menu));
            if (k.id === "terminal")
                continue;
            DesktopService.getDefaultApp(k.mimes[0], tag + k.id);
            // Browsers come from the menu category only: plenty of apps open https links.
            if (k.id !== "browser") {
                DesktopService.getHandlersForMimeType(k.mimes[0], tag + k.id);
                DesktopService.getAppsForMimeType(k.mimes[0], tag + k.id);
            }
        }
    }

    Connections {
        target: DesktopService
        function onGetDefaultAppResult(mimeType, desktopFileId, callbackId) {
            if (callbackId.startsWith(list.tag) && desktopFileId)
                list.put("current", callbackId.slice(list.tag.length), list.bare(desktopFileId));
        }
        function onGetHandlersForMimeResult(mimeType, apps, callbackId) {
            if (callbackId.startsWith(list.tag))
                list.addChoices(callbackId.slice(list.tag.length), (apps || []).map(a => a.id).filter(id => id));
        }
        function onGetAppsForMimeResult(mimeType, appIds, callbackId) {
            // Only the shell's own hidden handlers (its notepad); the rest came above.
            if (callbackId.startsWith(list.tag))
                list.addChoices(callbackId.slice(list.tag.length), (appIds || []).filter(id => /^(archelon\.shell|dev\.duxlabs\.shell)\./.test(list.bare(id))));
        }
    }
    FileView {
        id: terminals
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/xdg-terminals.list"
        printErrors: false
        atomicWrites: true
        onLoaded: {
            const first = text().split("\n").map(l => l.trim()).find(l => l && !l.startsWith("#"));
            if (first)
                list.put("current", "terminal", list.bare(first));
        }
    }

    Repeater {
        model: list.kinds.filter(k => !k.more || list.more)
        Column {
            id: kind
            required property var modelData
            required property int index
            readonly property bool open: list.openKind === modelData.id
            readonly property string now: list.current[modelData.id] || ""
            readonly property var options: (modelData.id === "terminal" ? [] : [{ id: list.chooser, name: "Ask each time" }])
                .concat((list.choices[modelData.id] || []).filter(c => c.id !== list.chooser))
            width: list.width
            Line {
                ui: list.ui
                first: kind.index === 0
                icon: kind.modelData.icon
                title: kind.modelData.label
                detail: kind.now ? list.nameOf(kind.now) : "Not set"
                active: kind.open
                buttons: [{ icon: kind.open ? "expand_less" : "expand_more", key: "open" }]
                onClicked: list.openKind = kind.open ? "" : kind.modelData.id
                onPressed: list.openKind = kind.open ? "" : kind.modelData.id
            }
            Repeater {
                model: kind.open ? kind.options : []
                Line {
                    required property var modelData
                    ui: list.ui
                    icon: modelData.id === kind.now ? "radio_button_checked" : "radio_button_unchecked"
                    title: modelData.name
                    active: modelData.id === kind.now
                    onClicked: list.choose(kind.modelData.id, modelData.id)
                }
            }
            Line {
                visible: kind.open && kind.options.length === 0
                ui: list.ui
                icon: "info"
                title: "No installed app handles this"
            }
        }
    }
    Line {
        ui: list.ui
        icon: list.more ? "expand_less" : "more_horiz"
        title: list.more ? "Fewer" : "More"
        detail: list.more ? "" : "Calendar, maps, archives, office files"
        onClicked: list.more = !list.more
    }
}
