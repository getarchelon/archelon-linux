// Beacon (Super + Space): one search for everything. Apps, open windows,
// files, every setting, Archelon's own actions, quick answers (sums, units, money,
// colours, dates). The thinking is in beacon.js (tested in Node), the look
// in ArchelonBeaconView.qml. IPC: beacon (or the older archelonSpotlight) toggle | open | close | search <text>
// | apps | scope <apps|files|settings|windows|plugins|dev>.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.DCommon.Common
import qs.Common as AppCommon   // AppCommon.Paths: qs.DCommon.Common has a Paths of its own, without the icon index
import "beacon.js" as Sp
import "../ArchelonSettings/settings.js" as Set
import "../ArchelonSettings/schema.js" as SetSchema
import "../../Services/plugins.js" as PluginJs

Scope {
    id: root

    property bool open: false
    property string query: ""
    property var rows: []
    property int selected: -1
    property var rates: null
    property var files: []        // from fd, for the current query
    property var recent: []       // recently used files
    property string armed: ""     // an action that asks for a second Enter (shut down...)
    // Browsing: a scope narrows the search to one kind of thing (shown as a chip in the
    // search box: "Apps ›"), and in Apps a category drills down ("Apps › Games").
    property string scope: ""     // "", apps, files, settings, windows, plugins, dev
    property string category: ""  // apps: a key from Sp.CATEGORIES; plugins: a page ("create", "browse", "p:<id>")
    property var pluginIndex: null   // archelon-plugin's index.json (Beacon entries, plugins, the catalog)
    readonly property var chips: {
        const out = [];
        if (scope)
            out.push(Sp.SCOPES[scope].name);
        if (scope === "dev")
            out.push("Install");   // Developer › Install
        if (category)
            out.push(scope === "plugins" ? Sp.pluginPageName(pluginIndex, category) : (Sp.categoryByKey(category) || {}).name || "");
        return out;
    }
    readonly property string placeholder: scope === "plugins" && category === "create" ? "Describe the plugin you want…"
                                        : scope === "plugins" && category ? "Search " + Sp.pluginPageName(pluginIndex, category).toLowerCase() + "…"
                                        : category ? "Search " + ((Sp.categoryByKey(category) || {}).name || "").toLowerCase() + "…"
                                        : scope ? Sp.SCOPES[scope].hint + "…" : "Search apps, files, settings…"
    readonly property string home: Quickshell.env("HOME") || ""

    // Put text in the search box (the box lives in each screen's window, below).
    signal fillQuery(string text)
    readonly property string cache: (Quickshell.env("XDG_CACHE_HOME") || home + "/.cache") + "/archelon"

    function show(text) {
        query = text || "";
        armed = "";
        scope = "";
        category = "";
        open = true;
        ArchelonPluginHost.query(query);
        refreshRates.running = true;
        if ((AppSearchService.applications || []).length === 0)
            AppSearchService.refreshApplications();
        recentFile.reload();
        rebuild();
        fillQuery(query);
    }
    // Open straight into a scope ("apps", "files", "settings", "windows", "plugins"),
    // maybe with text typed: the old app drawer and launcher calls land here
    // (PopoutService.openDankLauncherV2*, toggleAppDrawer, `archelon-shell ipc call launcher ...`).
    function showScope(sc, text) {
        show("");
        if (sc && Sp.SCOPES[sc]) {
            scope = sc;
            query = text || "";
            rebuild();
            fillQuery(query);
        } else if (text) {
            edited(text);
            fillQuery(query);
        }
    }
    function toggleScope(sc, text) {
        if (open)
            hide();
        else
            showScope(sc, text);
    }
    // Plugins › Create › Build with: straight to the agent choice for a description
    // (Settings' "Create a plugin" and `archelon-shell ipc call beacon buildPlugin`).
    function showPluginBuild(want) {
        showScope("plugins", "");
        enter("plugins", want ? "build:" + want : "create");
    }

    // A plugin's own page (its entries, what it may do): `beacon plugin themes` is the menu
    // archelon-theme opens when it's started with nothing to set.
    function showPluginPage(id) {
        showScope("plugins", "");
        enter("plugins", "p:" + id);
    }

    // The agents installed, for "Build it with" (archelon-plugin-create --agents: command:Name).
    property var agents: []
    Process {
        id: agentList
        running: true
        command: ["archelon-plugin-create", "--agents"]
        stdout: StdioCollector {
            onStreamFinished: root.agents = text.split("\n").filter(l => l.indexOf(":") > 0)
                .map(l => ({ cmd: l.slice(0, l.indexOf(":")), name: l.slice(l.indexOf(":") + 1) }))
        }
    }
    onOpenChanged: if (open) agentList.running = true

    Component.onCompleted: PopoutService.archelonBeacon = root

    function hide() {
        open = false;
        fd.running = false;
        ArchelonPluginHost.query("");
    }

    // Into a scope (and maybe a category), with the search box cleared.
    function enter(sc, cat) {
        scope = sc;
        category = cat || "";
        query = "";
        rebuild();
        fillQuery("");
    }
    // One step back out: the category, then the scope. False if there was none.
    function back() {
        if (category)
            category = "";
        else if (scope)
            scope = "";
        else
            return false;
        query = "";
        rebuild();
        fillQuery("");
        return true;
    }
    // Typing "apps " or "settings wifi" turns the word into the scope's chip.
    function edited(text) {
        const t = !scope ? Sp.scopeTyped(text) : null;
        if (t) {
            scope = t.scope;
            category = "";
            query = t.rest;
            rebuild();
            fillQuery(t.rest);
            return;
        }
        query = text;
        rebuild();
    }
    // Tab: into the scope offered for what's typed ("instal" → Apps), else down a row.
    function tab() {
        const r = rows[selected];
        if (r && (r.kind === "scope" || r.kind === "category")) {
            activate(selected, 0);
            return;
        }
        const offer = rows.findIndex(x => x.kind === "scope");
        if (offer >= 0 && query.trim()) {
            activate(offer, 0);
            return;
        }
        move(1);
    }

    function appRow(a, extra) {
        return Object.assign({ type: "item", title: a.name, subtitle: a.comment || a.genericName || "", iconSource: iconFor(a.icon),
                               icon: "apps", tag: Sp.categoryOf(Sp.appCategories(a)).name.toLowerCase(), hint: "↵ open", kind: "app", entry: a }, extra || {});
    }
    function allApps() {
        return (AppSearchService.getVisibleApplications() || []).filter(a => a && a.name);
    }
    function scopeRow(sc, subtitle) {
        return { type: "item", title: sc === "apps" ? "Browse apps by use" : sc === "plugins" ? "Plugins"
                                    : sc === "dev" ? "Developer apps to install" : "Browse " + Sp.SCOPES[sc].name.toLowerCase(),
                 subtitle: subtitle, icon: Sp.SCOPES[sc].icon, tag: "", hint: "⇥ browse", kind: "scope", scope: sc };
    }

    // The rows for a scope.
    function scopedRows(q) {
        const out = [];
        if (scope === "apps") {
            const apps = allApps();
            if (category) {
                const c = Sp.categoryByKey(category);
                const mine = apps.filter(a => Sp.categoryOf(Sp.appCategories(a)).key === category)
                    .filter(a => !q || Sp.best(q, a.name, [a.genericName || "", a.comment || ""].concat(a.keywords || [])) > 0)
                    .sort((x, y) => x.name.localeCompare(y.name));
                out.push({ type: "header", title: c.name + " · " + mine.length });
                for (const a of mine)
                    out.push(appRow(a));
            } else if (q) {
                const found = AppSearchService.searchApplications(q) || [];
                out.push({ type: "header", title: "Apps · " + found.length });
                for (const a of found.slice(0, 60))
                    out.push(appRow(a));
            } else {
                const groups = Sp.groupApps(apps);
                out.push({ type: "header", title: "By use" });
                for (const g of groups)
                    out.push({ type: "item", title: g.cat.name, icon: g.cat.icon, tag: String(g.apps.length),
                               subtitle: g.apps.slice(0, 4).map(a => a.name).join(", ") + (g.apps.length > 4 ? "…" : ""),
                               hint: "↵ show ›", kind: "category", category: g.cat.key });
                out.push({ type: "header", title: "All apps · " + apps.length });
                for (const a of apps.slice().sort((x, y) => x.name.localeCompare(y.name)))
                    out.push(appRow(a));
            }
        } else if (scope === "files") {
            const fl = fileItems(q);
            out.push({ type: "header", title: q ? "Files" : "Recent files" });
            for (const f of fl)
                out.push(Object.assign({ type: "item" }, f));
        } else if (scope === "settings") {
            const st = q ? settingItems(q) : [];
            out.push({ type: "header", title: q ? "Settings · " + st.length : "Type what you want to change" });
            for (const r of st)
                out.push(Object.assign({ type: "item" }, r));
        } else if (scope === "plugins") {
            for (const r of Sp.pluginRows(pluginIndex, category, q, root.agents))
                out.push(r.type === "item" && r.kind === "action"
                         ? Object.assign({ boost: 0 }, r) : r);
        } else if (scope === "dev") {
            for (const r of Sp.devRows(devList, q))
                out.push(r);
        } else if (scope === "windows") {
            const w = windowItems().filter(x => !q || Sp.best(q, x.title, x.keywords || []) > 0);
            out.push({ type: "header", title: "Open windows · " + w.length });
            for (const x of w)
                out.push(Object.assign({ type: "item" }, x));
        }
        return out;
    }

    IpcHandler {
        target: "archelonSpotlight"
        function toggle(): void { root.open ? root.hide() : root.show(""); }
        function open(): void { root.show(""); }
        function close(): void { root.hide(); }
        function search(text: string): void { root.show(text); }
        function apps(): void { root.toggleScope("apps", ""); }
        function scope(name: string): void { root.showScope(name, ""); }
        function buildPlugin(want: string): void { root.showPluginBuild(want); }
        function plugin(id: string): void { root.showPluginPage(id); }
    }
    // The same as `beacon`: archelon-shell ipc call beacon toggle (archelonSpotlight stays
    // for binds and plugins written before the name).
    IpcHandler {
        target: "beacon"
        function toggle(): void { root.open ? root.hide() : root.show(""); }
        function open(): void { root.show(""); }
        function close(): void { root.hide(); }
        function search(text: string): void { root.show(text); }
        function apps(): void { root.toggleScope("apps", ""); }
        function scope(name: string): void { root.showScope(name, ""); }
        function buildPlugin(want: string): void { root.showPluginBuild(want); }
        function plugin(id: string): void { root.showPluginPage(id); }
    }

    // ---- sources ----------------------------------------------------------------
    function tilde(p) {
        return p.startsWith(home + "/") ? "~" + p.slice(home.length) : p;
    }
    // Through the shell's icon index, which also finds icons in sizes the theme doesn't
    // list (an AppImage's 1024x1024 one); a path in the desktop entry is used as it is.
    function iconFor(name) {
        if (!name)
            return "";
        return name.startsWith("/") ? AppCommon.Paths.toFileUrl(name) : AppCommon.Paths.themedIconPath(name);
    }

    function appItems(q) {
        // The shell's app search matches well (names, desktop ids, keywords, use), so
        // its results count for a lot, in its order: typing an app's name finds the app.
        const apps = q ? AppSearchService.searchApplications(q) : [];
        return apps.slice(0, 12).map((a, i) => ({
            title: a.name, subtitle: a.comment || a.genericName || "", keywords: [a.genericName || "", a.id || ""].concat(a.keywords || []),
            iconSource: iconFor(a.icon), icon: "apps", tag: Sp.categoryOf(Sp.appCategories(a)).name.toLowerCase(), hint: "↵ open", minScore: 760 - i * 30, boost: 60,
            kind: "app", entry: a
        }));
    }
    function windowItems() {
        const out = [];
        for (const t of Hyprland.toplevels?.values ?? []) {
            const ipc = t.lastIpcObject || {};
            const cls = ipc.class || "";
            if (!t.title || cls.startsWith("org.quickshell"))
                continue;
            out.push({ title: t.title, subtitle: (cls || "window") + " · " + (ipc.workspace?.name || ""),
                       keywords: [cls], iconSource: iconFor(cls.toLowerCase()), icon: "select_window", boost: -80,
                       tag: "window", hint: "↵ go there", kind: "window", address: ipc.address || ("0x" + t.address) });
        }
        return out;
    }
    readonly property var settingsIndex: Set.searchIndex(SetSchema.SECTIONS)
    function settingItems(q) {
        if (!q)
            return [];
        // Archelon Settings' own index: every row of every section and page.
        return Set.search(settingsIndex, q, 8).map(e => ({
            title: e.label,
            subtitle: e.kind === "section" ? (e.hint || "Settings") : [e.sectionTitle, e.pageTitle, e.group].filter(x => x).join(" › "),
            keywords: e.weak, icon: e.icon, tag: "setting", hint: "↵ open", minScore: 200, boost: -200,
            kind: "setting", setting: e
        }));
    }
    function actionItems() {
        return Sp.actions().map(a => Object.assign({}, a, {
            tag: "action", hint: a.confirm ? "↵ twice" : "↵ run", kind: "action", boost: 80
        })).concat(Sp.pluginActions(pluginIndex).map(a => Object.assign({}, a, {
            tag: "plugin", hint: a.confirm ? "↵ twice" : "↵ run", kind: "action", boost: 60
        }))).concat([Sp.devEntry()]);   // Developer: into its page (kind "scope")
    }
    // Files and folders in the ordinary search follow Settings › Beacon ("Include
    // files/folders in results"); the Files scope always shows both.
    readonly property bool filesInResults: SettingsData.dankLauncherV2IncludeFilesInAll ?? true
    readonly property bool foldersInResults: SettingsData.dankLauncherV2IncludeFoldersInAll ?? true
    function fileItems(q, mixed) {
        const seen = {};
        const out = [];
        const add = (path, minScore) => {
            const dir = path.endsWith("/");
            const p = dir ? path.slice(0, -1) : path;
            if (seen[p] || !p)
                return;
            if (mixed && (dir ? !foldersInResults : !filesInResults))
                return;
            seen[p] = true;
            const name = p.slice(p.lastIndexOf("/") + 1);
            out.push({ title: name, subtitle: tilde(p.slice(0, p.lastIndexOf("/")) || "/"), icon: dir ? "folder" : "description",
                       tag: dir ? "folder" : "file", hint: "↵ open · ⌥↵ folder", minScore: minScore, kind: "file", path: p, dir: dir });
        };
        for (const r of recent)
            if (Sp.score(q, r.slice(r.lastIndexOf("/") + 1)) > 0)
                add(r, 0);
        for (const f of files)
            add(f, 150);
        return out;
    }

    // ---- building the list -------------------------------------------------------
    property var pluginFound: ({ first: [], rest: [] })
    function rebuild() {
        const q = query.trim();
        let out = [];
        pluginFound = { first: [], rest: [] };
        if (scope) {
            out = scopedRows(q);
        } else if (!q) {
            // Nothing typed: what you use most, the big helpers, and ideas.
            const ranking = AppUsageHistoryData.appUsageRanking || {};
            const apps = (AppSearchService.getVisibleApplications() || [])
                .filter(a => ranking[a.id])
                .sort((a, b) => (ranking[b.id].usageCount || 0) - (ranking[a.id].usageCount || 0))
                .slice(0, 5);
            if (apps.length) {
                out.push({ type: "header", title: "Often used" });
                for (const a of apps)
                    out.push(appRow(a, { subtitle: a.comment || "" }));
            }
            out.push({ type: "header", title: "Browse" });
            const n = allApps().length;
            out.push(scopeRow("apps", n + " apps installed, grouped by what they're for"));
            out.push(scopeRow("files", "Recently used files and folders"));
            out.push(scopeRow("plugins", "Yours, more to install, or make one with an agent"));
            out.push(scopeRow("dev", "Editors, runtimes, Docker and dev apps: one-click installs"));
            out.push({ type: "header", title: "Archelon" });
            for (const a of actionItems().filter(a => ["update"].includes(a.id)))
                out.push(Object.assign({ type: "item" }, a));
            out.push({ type: "header", title: "Try" });
            for (const t of ["128 * 3.5", "5 km in miles", "20 usd in gbp", "#0ea5e9", "days until christmas", "theme ocean"])
                out.push({ type: "try", title: t, icon: "lightbulb", tag: "", hint: "↵ try it", kind: "try" });
        } else {
            const ans = Sp.answer(q, rates, new Date());
            if (ans)
                out.push({ type: "answer", title: ans.text, subtitle: ans.detail || "", icon: ans.icon,
                           swatch: ans.kind === "colour" ? ans.hex : "", hint: "↵ copy", kind: "answer", copy: ans.text });
            // Plugins' search providers ([[beacon_provider]]): one whose prefix was typed
            // ("focus 10") on top, the others after the usual results.
            pluginFound = PluginJs.resultRows(ArchelonPluginHost.providers, ArchelonPluginHost.results, q);
            for (const r of pluginFound.first)
                out.push(r);
            const ranked = Sp.rank(q, {
                "Apps": appItems(q), "Windows": windowItems(), "Archelon": actionItems(),
                "Settings": settingItems(q), "Files": fileItems(q, true)
            }, { Apps: 5, Windows: 3, Archelon: 4, Settings: 3, Files: 5 });
            for (const g of ranked.groups) {
                out.push({ type: "header", title: g.name });
                for (const it of g.items)
                    out.push(Object.assign({ type: "item" }, it));
            }
            for (const r of pluginFound.rest)
                out.push(r);
            // "apps", "instal", "sett": offer to browse that kind (Tab).
            const offer = Sp.scopeSuggest(q);
            if (offer) {
                out.push({ type: "header", title: "Browse" });
                out.push(scopeRow(offer, offer === "apps" ? allApps().length + " apps installed, grouped by what they're for"
                                                         : Sp.SCOPES[offer].hint));
            }
        }
        rows = out;
        // The first thing worth choosing: the answer or best result.
        const first = out.findIndex(r => r.type !== "header");
        selected = first;
        autoSelected = first;
        armed = "";
    }
    property int autoSelected: -1   // where rebuild put the selection (moving it is yours)

    function move(delta) {
        if (rows.length === 0)
            return;
        let i = selected;
        const step = delta > 0 ? 1 : -1;
        for (let n = 0; n < Math.abs(delta); n++) {
            let j = i + step;
            while (j >= 0 && j < rows.length && rows[j].type === "header")
                j += step;
            if (j < 0 || j >= rows.length)
                break;
            i = j;
        }
        selected = i;
        armed = "";
    }

    // ---- doing it -----------------------------------------------------------------
    function run(argv) {
        Quickshell.execDetached(argv);
    }
    function activate(i, modifiers) {
        const r = rows[i];
        const q = query.trim();
        if (!r)
            return;
        switch (r.kind) {
        case "answer":
            run(["wl-copy", r.copy]);
            ToastService.showInfo("Copied " + r.copy);
            break;
        case "pluginResult":                  // a plugin's search result: its action, or copy
            if (r.action)
                ArchelonPluginHost.activate(r.plugin, r.action, r.args);
            else if (r.copy) {
                run(["wl-copy", r.copy]);
                ToastService.showInfo("Copied " + r.copy);
            } else
                return;
            break;
        case "app":
            SessionService.launchDesktopEntry(r.entry);
            AppUsageHistoryData.addAppUsage(r.entry);
            break;
        case "window":
            Hyprland.dispatch('hl.dsp.focus({ window = "address:' + r.address + '" })');
            break;
        case "setting":
            if (PopoutService.archelonSettings)
                PopoutService.archelonSettings.show(r.setting.section + (r.setting.page ? "/" + r.setting.page : ""), r.setting.index);
            break;
        case "action":
            if (r.confirm && armed !== r.id) {
                armed = r.id;               // shut down & co: a second Enter does it
                const copy = rows.slice();
                copy[i] = Object.assign({}, r, { subtitle: r.confirmText || "Press ↵ again to " + r.title.toLowerCase(), hint: "↵ again" });
                rows = copy;
                return;
            }
            if (r.hypr)
                run(["hyprctl", "eval", r.hypr]);
            else
                run(r.run);
            break;
        case "file":
            if (modifiers & Qt.AltModifier)
                run(["xdg-open", r.dir ? r.path : r.path.slice(0, r.path.lastIndexOf("/")) || "/"]);
            else
                run(["xdg-open", r.path]);
            break;
        case "scope":
            enter(r.scope, "");
            return;
        case "category":
            enter("apps", r.category);
            return;
        case "page":                          // Plugins › a page
            enter("plugins", r.page);
            return;
        case "none":                          // an information row
            return;
        case "try":
            query = r.title;
            fillQuery(r.title);
            rebuild();
            return;
        }
        hide();
    }

    // ---- files: fd as you type, plus the recently used list -----------------------
    Timer {
        id: fdDelay
        interval: 140
        onTriggered: {
            const q = root.query.trim();
            fd.running = false;
            root.files = [];
            if (q.length < 2 || Sp.answer(q, root.rates, new Date()))
                return;
            // In the ordinary search, look only for what it may show.
            const mixed = root.scope !== "files";
            if (mixed && !root.filesInResults && !root.foldersInResults)
                return;
            fd.command = ["fd", "--color", "never", "--max-results", "40", "--ignore-case", "--fixed-strings",
                          "--exclude", "node_modules", q, root.home];
            fd.running = true;
        }
    }
    Process {
        id: fd
        stdout: StdioCollector {
            onStreamFinished: {
                root.files = text.split("\n").filter(l => l.length > 0);
                if (root.open)
                    root.rebuild();
            }
        }
    }
    FileView {
        id: recentFile
        path: (Quickshell.env("XDG_DATA_HOME") || root.home + "/.local/share") + "/recently-used.xbel"
        printErrors: false
        onLoaded: {
            const hrefs = [];
            const re = /href="file:\/\/([^"]+)"/g;
            let m;
            const t = recentFile.text();
            while ((m = re.exec(t)) !== null)
                hrefs.push(decodeURIComponent(m[1]));
            root.recent = hrefs.reverse().slice(0, 60);
        }
    }

    // ---- plugins: what their search providers found (archelon-plugin serve, debounced there)
    onQueryChanged: if (open && !scope) ArchelonPluginHost.query(query)
    onScopeChanged: {
        if (scope)
            ArchelonPluginHost.query("");
        if (scope === "dev")
            devLister.running = true;
    }

    // ---- the Developer menu: what archelon-dev offers and what's installed -------------
    property var devList: null   // null until archelon-dev answers; [] when it isn't there
    Process {
        id: devLister
        command: ["archelon-dev", "list", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(text);
                    root.devList = Array.isArray(list) ? list : [];
                } catch (e) {
                    root.devList = [];
                }
                if (root.open && root.scope === "dev")
                    root.rebuild();
            }
        }
    }
    Connections {
        target: ArchelonPluginHost
        function onResultsChanged() {
            if (!root.open || root.scope || !root.query.trim())
                return;
            // Results arrive while you look: keep the row you're on.
            const was = root.rows[root.selected];
            const moved = root.selected !== root.autoSelected;
            root.rebuild();
            const i = was && moved ? root.rows.findIndex(r => r.type === was.type && r.title === was.title) : -1;
            if (i >= 0)
                root.selected = i;
        }
    }

    // ---- plugins: archelon-plugin keeps this file up to date ----------------------------
    FileView {
        id: pluginIndexFile
        path: (Quickshell.env("XDG_STATE_HOME") || root.home + "/.local/state") + "/archelon/plugins/index.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.pluginIndex = JSON.parse(pluginIndexFile.text());
            } catch (e) {
                root.pluginIndex = null;
            }
            if (root.open)
                root.rebuild();
        }
    }

    // ---- money: today's rates (ECB, via frankfurter), at most twice a day -----------
    // Kept only if it really holds rates (a moved service once answered with an HTML
    // page); a cached file without them is fetched again.
    Process {
        id: refreshRates
        command: ["sh", "-c", "f=\"$1/rates.json\"; mkdir -p \"$1\"; "
                  + "if [ -z \"$(find \"$f\" -mmin -720 2>/dev/null)\" ] || ! grep -q '\"rates\"' \"$f\" 2>/dev/null; then "
                  + "curl -fsSL --max-time 6 https://api.frankfurter.dev/v1/latest -o \"$f.tmp\" "
                  + "&& grep -q '\"rates\"' \"$f.tmp\" && mv \"$f.tmp\" \"$f\"; rm -f \"$f.tmp\"; fi; cat \"$f\" 2>/dev/null",
                  "sh", root.cache]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.rates = JSON.parse(text);
                    if (root.open)
                        root.rebuild();   // "20 usd in gbp" typed before the rates came
                } catch (e) {}
            }
        }
    }

    // ---- the window -------------------------------------------------------------------
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            readonly property bool here: Hyprland.focusedMonitor?.name === modelData.name

            visible: root.open && here
            anchors { top: true; bottom: true; left: true; right: true }
            WlrLayershell.namespace: "archelon:beacon"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusiveZone: -1
            color: Qt.rgba(0, 0, 0, 0.28)

            MouseArea {
                anchors.fill: parent
                onClicked: root.hide()   // a click outside closes it
            }

            ArchelonBeaconView {
                id: view
                width: Math.min(720, win.width - 48)
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round(win.height * 0.16)
                accent: Theme.primary
                surface: Theme.surfaceContainer
                text: Theme.surfaceText
                muted: Theme.surfaceVariantText
                font: Theme.fontFamily
                mono: Theme.monoFontFamily
                iconFont: Fonts.icons
                radius: Math.max(2, Math.min(Theme.cornerRadius, 10))
                rows: root.rows
                selected: root.selected
                busy: fd.running
                chips: root.chips
                placeholder: root.placeholder
                onEdited: text => {
                    root.edited(text);
                    fdDelay.restart();
                }
                onBack: root.back()
                onTab: root.tab()
                onMove: delta => root.move(delta)
                onActivate: (row, modifiers) => root.activate(row, modifiers)
                onHoveredRow: row => { root.selected = row; root.armed = ""; }
                onClose: if (!root.back()) root.hide()   // Esc: out of a scope first

                // A click inside doesn't close it.
                MouseArea { anchors.fill: parent; z: -1; onClicked: {} }
            }

            onVisibleChanged: if (visible) {
                view.query = root.query;
                view.focusInput();
            }

            Connections {
                target: root
                function onFillQuery(text) {
                    view.query = text;
                    view.focusInput();
                }
            }
        }
    }
}
