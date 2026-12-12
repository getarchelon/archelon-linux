// Archelon Settings: the window, and what its rows read and write.
//
// The rows are data (schema.js, format in SCHEMA.md); ArchelonSettingsView.qml draws them.
// This file connects them to where settings live:
//   "name"          SettingsData (~/.config/dms/settings.json)
//   "session:name"  SessionData (per session: do not disturb, night light, locale, ...)
//   "bar:name"      the bar being edited (SettingsData.barConfigs)
//   "cmd:name"      Archelon's tools (commands below: archelon-theme, ...)
//   "plugin:id:name" an Archelon plugin's setting (archelon-plugin's state.json, written
//                   with `archelon-plugin set`); plugins with a [[settings_page]] get their
//                   own page under Beacon & Plugins (Services/plugins.js)
// Every way of opening Settings (the bar, `archelon-shell ipc call settings ...`, Beacon, links)
// comes here through PopoutService.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.DCommon.Common
import "settings.js" as S
import "schema.js" as Schema
import "../../Services/plugins.js" as PluginJs

Scope {
    id: root

    property bool open: false
    property string section: "appearance"
    property string page: ""
    property string query: ""
    property string barId: ""                  // the bar `bar:` rows edit; "" = the first
    property var cmdState: ({})                // cmd: values, as last read
    readonly property var sections: PluginJs.withPluginPages(Schema.SECTIONS, pluginIndex)
    property var pluginIndex: null           // archelon-plugin's index.json
    property var pluginState: ({})           // and its state.json (the plugins' settings)
    readonly property string pluginDir: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state") + "/archelon/plugins"
    readonly property var sec: S.sectionById(sections, section)
    readonly property var index: S.searchIndex(sections)
    readonly property string home: Quickshell.env("HOME")
    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || home + "/.config"

    Component.onCompleted: {
        PopoutService.archelonSettings = root;
        const errs = S.check(sections);
        for (const e of errs)
            console.warn("Archelon Settings schema: " + e);
    }

    // ---- opening and closing ---------------------------------------------------------------
    function show(where, row) {
        if (where) {
            const r = S.resolve(sections, where);
            section = r.section;
            page = r.page;
        }
        refreshCommands();
        open = true;
        if (row !== undefined && row >= 0)
            Qt.callLater(() => view.focusSchemaRow(row));
    }
    function hide() { open = false; }
    function toggle(where) { open ? hide() : show(where); }

    IpcHandler {
        target: "archelonSettings"
        function open(where: string): void { root.show(where); }
        function toggle(): void { root.toggle(""); }
        function close(): void { root.hide(); }
        function sections(): string { return root.sections.map(s => s.id).join("\n"); }
    }

    // ---- values ------------------------------------------------------------------------------
    function bar() {
        const bars = SettingsData.barConfigs || [];
        return bars.find(b => b.id === barId) || bars[0] || null;
    }
    function get(key) {
        const k = S.parseKey(key);
        switch (k.store) {
        case "settings": return SettingsData[k.name];
        case "session": return SessionData[k.name];
        case "bar": { const b = bar(); return b ? b[k.name] : undefined; }
        case "cmd": return cmdState[k.name];
        case "plugin": {
            const at = k.name.indexOf(":");
            const p = ((pluginIndex && pluginIndex.plugins) || []).find(x => x.id === k.name.slice(0, at));
            return p ? PluginJs.settingValue(pluginState, p, k.name.slice(at + 1)) : undefined;
        }
        }
        return undefined;
    }
    function setPlugin(pid, name, value) {
        const st = JSON.parse(JSON.stringify(pluginState || {}));
        st.settings = st.settings || {};
        st.settings[pid] = Object.assign({}, st.settings[pid] || {});
        st.settings[pid][name] = value;
        pluginState = st;                    // show it at once; the file catches up
        Quickshell.execDetached(["archelon-plugin", "set", pid, name, JSON.stringify(value)]);
    }
    FileView {
        path: root.pluginDir + "/index.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.pluginIndex = JSON.parse(text()); } catch (e) { root.pluginIndex = null; } }
    }
    FileView {
        path: root.pluginDir + "/state.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.pluginState = JSON.parse(text()); } catch (e) {} }
    }
    function set(key, value, rowIndex) {
        const k = S.parseKey(key);
        switch (k.store) {
        case "settings": SettingsData.set(k.name, value); break;
        case "session": SessionData.set(k.name, value); break;
        case "bar": { const b = bar(); if (b) { const patch = {}; patch[k.name] = value; SettingsData.updateBarConfig(b.id, patch); } break; }
        case "cmd": setCommand(k.name, value); break;
        case "plugin": { const at = k.name.indexOf(":"); setPlugin(k.name.slice(0, at), k.name.slice(at + 1), value); break; }
        }
        const row = S.rowsOf(sec, page)[rowIndex];
        if (row && row.after)
            call(row.after, value);
    }

    // ---- Archelon's tools: cmd: values ------------------------------------------------------------
    // read: a command whose output is the value (trimmed), or a function of the shell's
    // state; write: the command that sets it.
    readonly property var commands: ({
        theme: { read: () => themeName(), write: v => ["archelon-theme", v] },
        mode: { read: () => SessionData.isLightMode ? "light" : "dark", write: v => ["archelon-theme", v] },
        autoUpdate: { status: true, write: v => ["archelon-update", "--auto", v ? "on" : "off"] },
        networkPreference: { read: () => NetworkService.userPreference, set: v => NetworkService.setNetworkPreference(v) },
        hasBattery: { read: () => BatteryService.batteryAvailable },
        greeterAvailable: { read: () => GreeterService.available }
    })
    property var themeHex: ({})                 // preset name -> #hex, from archelon-theme list
    function themeName() {
        const seed = String(SettingsData.matugenSeedColor || "").toLowerCase();
        if (!seed)
            return "wallpaper";
        for (const n in themeHex)
            if (themeHex[n] === seed)
                return n;
        return seed;
    }
    function setCommand(name, value) {
        const c = commands[name];
        if (!c)
            return console.warn("Archelon Settings: no command " + name);
        const s = Object.assign({}, cmdState);
        s[name] = value;
        cmdState = s;                                // show it at once; the tool catches up
        if (c.set)
            c.set(value);
        else if (c.write)
            Quickshell.execDetached(c.write(value));
    }
    function refreshCommands() {
        const s = Object.assign({}, cmdState);
        for (const n in commands)
            if (commands[n].read)
                s[n] = commands[n].read();
        cmdState = s;
        for (let i = 0; i < cmdFiles.count; i++)
            cmdFiles.objectAt(i).reload();
        themeList.running = true;
        updateStatus.running = true;
    }
    function putCmd(name, value) {
        const s = Object.assign({}, cmdState);
        s[name] = value;
        cmdState = s;
    }
    // cmd: values kept in a file: its text (parse: text -> value), or `fallback` without one.
    Instantiator {
        id: cmdFiles
        model: Object.keys(root.commands).filter(n => root.commands[n].file)
        delegate: FileView {
            required property string modelData
            readonly property var c: root.commands[modelData]
            path: c.file
            printErrors: false
            onLoaded: root.putCmd(modelData, c.parse ? c.parse(text()) : (text().trim() || c.fallback))
            onLoadFailed: root.putCmd(modelData, c.fallback)
        }
    }
    // archelon-update --status: whether it checks by itself.
    Process {
        id: updateStatus
        command: ["archelon-update", "--status"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.putCmd("autoUpdate", !!JSON.parse(text).auto); } catch (e) {} }
        }
    }
    Process {
        id: themeList
        command: ["archelon-theme", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const map = {};
                for (const line of text.split("\n")) {
                    const m = /^\s+([a-z]+)\s+(#[0-9a-fA-F]{6})\s/.exec(line);
                    if (m)
                        map[m[1]] = m[2].toLowerCase();
                }
                root.themeHex = map;
                const s = Object.assign({}, root.cmdState);
                s.theme = root.themeName();
                root.cmdState = s;
            }
        }
    }

    // ---- actions: `run` starts a program, `call` one of these ----------------------------------
    // `call` (an action) and `after` (once a value changed) names, from schema.js. `after`
    // gets the new value.
    readonly property var calls: ({
        testNotification: () => NotificationService.sendTestNotifications(),
        nextWallpaper: () => WallpaperCyclingService.cycleNextManually(),
        showShortcutCheatsheet: () => PopoutService.showKeybindsModal(),
        clearLauncherHistory: () => AppUsageHistoryData.clear(),
        applyChargeLimit: () => { chargeLimit.running = true; },
        setDoNotDisturb: v => SessionData.setDoNotDisturb(v),
        applyMonoAudio: v => AudioService.setMonoSetting(v, ok => { if (!ok) SettingsData.set("audioMono", !v); }),
        applyDisplayGamma: v => NightModeService.setDisplayGamma(v),
        applyDisplayContrast: v => NightModeService.setDisplayContrast(v),
        applyUpdaterInterval: v => SystemUpdateService.setInterval(v)
    })
    // The battery's charge limit, written to every battery's threshold file (as root);
    // a toast says if this hardware has none.
    Process {
        id: chargeLimit
        command: ["pkexec", "sh", "-c",
            'found=0; for bat in /sys/class/power_supply/BAT*; do for file in charge_control_limit_max charge_stop_threshold charge_control_end_threshold; do '
            + 'if [ -f "$bat/$file" ]; then found=1; echo "$1" > "$bat/$file" || exit 1; break; fi; done; done; [ "$found" = 1 ] || exit 3',
            "sh", String(Math.round(SettingsData.batteryChargeLimit || 100))]
        onExited: code => {
            if (code === 3)
                ToastService.showError("This battery has no charge limit", "No charge threshold file under /sys/class/power_supply.");
            else if (code === 0)
                ToastService.showInfo("Charge limit set to " + Math.round(SettingsData.batteryChargeLimit) + "%");
            else if (code !== 126 && code !== 127)
                ToastService.showError("Couldn't set the charge limit", "Exit code " + code);
        }
    }

    function call(name, arg) {
        const f = calls[name];
        if (!f)
            return console.warn("Archelon Settings: no call " + name);
        f(arg);
    }
    function act(rowIndex) {
        const row = S.rowsOf(sec, page)[rowIndex];
        if (!row)
            return;
        if (row.run)
            Quickshell.execDetached(row.terminal
                ? ["archelon-terminal", "--title=" + row.action, "--hold", "--"].concat(row.run)
                : row.run);
        else if (row.call)
            call(row.call, row);
    }

    // Windows minimise to the Dock only where they float: the mode of the workspace in
    // front, as user/classic.lua writes it.
    property bool floatingDesktop: false
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/archelon-desktop-mode"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.floatingDesktop = text().trim() === "classic"
        onLoadFailed: root.floatingDesktop = false
    }

    // ---- the window ----------------------------------------------------------------------------
    FloatingWindow {
        id: win
        visible: root.open
        title: "Settings"
        implicitWidth: 1020
        implicitHeight: 700
        color: Theme.surfaceContainer
        onVisibleChanged: if (visible) view.focusInput(); else root.open = false

        ArchelonSettingsView {
            id: view
            anchors.fill: parent
            accent: Theme.primary
            surface: Theme.surfaceContainer
            text: Theme.surfaceText
            muted: Theme.surfaceVariantText
            font: Theme.fontFamily
            mono: Theme.monoFontFamily
            iconFont: Fonts.icons
            radius: Math.max(4, Math.min(Theme.cornerRadius, 12))
            framed: false
            windowControls: true
            canMinimize: root.floatingDesktop
            onStartMove: if (typeof win.startSystemMove === "function") win.startSystemMove()
            onToggleMaximize: win.maximized = !win.maximized
            onMinimize: Quickshell.execDetached(["hyprctl", "eval", 'require("user.classic").minimize()'])
            controller: root
            sections: root.sections.map(s => ({ id: s.id, title: s.title, icon: s.icon }))
            current: root.section
            crumbs: root.page ? [root.sec.title, S.pageTitle(root.sec, root.page)] : [root.sec ? root.sec.title : ""]
            blurb: root.page ? "" : (root.sec ? (root.sec.blurb || "") : "")
            cardsIn: S.cards(root.sec, root.page, k => root.get(k))
            getter: k => root.get(k)
            onSearched: text => results = S.search(root.index, text)
            onSetValue: (key, value, i) => root.set(key, value, i)
            onAct: i => root.act(i)
            onPick: id => { root.section = id; root.page = ""; }
            onOpenPage: p => root.page = p
            onBack: root.page = ""
            onOpenResult: i => {
                const e = view.results[i];
                if (!e)
                    return;
                root.section = e.section;
                root.page = e.page;
                view.query = "";
                Qt.callLater(() => view.focusSchemaRow(e.index));
            }
            onClose: root.hide()
        }
    }
}
