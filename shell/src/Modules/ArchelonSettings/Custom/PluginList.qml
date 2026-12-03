// Beacon › Plugins: Archelon's plugins (archelon-plugin). Each one on or off, its
// settings (the [settings] in its plugin.toml), update and remove; then plugins to install
// from the curated list, and "Create a plugin" (an agent builds it from a sentence, as in
// Beacon's Plugins › Create).
// Reads archelon-plugin's index.json (what Beacon reads) and state.json, both watched.
// Settings are written with `archelon-plugin set <id> <name> <value>` (it checks them).
// A plugin with a [[settings_page]] has its own page (Services/plugins.js adds it to this
// section), opened from here instead of its settings shown inline.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Services
import "parts"
import "parts/Memo.js" as Memo
import "../../../Services/plugins.js" as PluginJs

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    readonly property string home: Quickshell.env("HOME")
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state") + "/archelon/plugins"
    property var pluginIndex: null
    property var stateData: ({})
    property var specs: Memo.get("PluginList.specs", ({}))        // id -> {name: {type, default, label, min, max, choices}}
    property string openId: Memo.get("PluginList.open", "")
    property string armed: ""
    property string idea: ""

    readonly property var plugins: (pluginIndex && pluginIndex.plugins) || []
    readonly property var catalog: ((pluginIndex && pluginIndex.catalog) || []).filter(c => !c.installed)

    function toggle(id) { openId = Memo.put("PluginList.open", openId === id ? "" : id); armed = ""; }
    function terminal(title, argv) {
        Quickshell.execDetached(["archelon-terminal", "--title=" + title, "--hold", "--"].concat(argv));
    }
    function value(pid, name, spec) {
        const s = (stateData.settings || {})[pid] || {};
        return s[name] !== undefined ? s[name] : spec["default"];
    }
    function setSetting(pid, name, spec, v) {
        if (spec.type === "int")
            v = Math.round(Number(v));
        else if (spec.type === "float")
            v = Number(v);
        if ((spec.type === "int" || spec.type === "float") && (!isFinite(v) || (spec.min !== undefined && v < spec.min) || (spec.max !== undefined && v > spec.max)))
            return;
        const st = JSON.parse(JSON.stringify(stateData || {}));
        st.settings = st.settings || {};
        st.settings[pid] = Object.assign({}, st.settings[pid] || {});
        st.settings[pid][name] = v;
        stateData = st;                      // show it at once; the file catches up
        Quickshell.execDetached(["archelon-plugin", "set", pid, name, JSON.stringify(v)]);
    }
    function settingsOf(pid) {
        const s = specs[pid] || {};
        return Object.keys(s).map(k => ({ name: k, spec: s[k] }));
    }
    readonly property var events: ({
        "login": "at login", "post-update": "after updates", "theme-set": "when the colours change",
        "style-set": "when the look changes", "lock": "when the screen locks", "unlock": "when it unlocks",
        "idle": "when you're away", "active": "when you're back", "resume": "after sleep",
        "battery-low": "when the battery is low", "power-changed": "when the charger goes in or out",
        "network-changed": "when the network changes", "workspace-changed": "when you switch workspace",
        "notification": "when a notification arrives", "wallpaper-set": "when the wallpaper changes"
    })
    function about(p) {
        const out = [];
        if ((p.actions || []).length)
            out.push(p.actions.length === 1 ? "Adds “" + p.actions[0].title + "” to Beacon" : "Adds " + p.actions.length + " things to Beacon");
        if ((p.shortcuts || []).length)
            out.push("Shortcuts: " + p.shortcuts.join(", "));
        out.push(...PluginJs.contributions(p));
        if ((p.hooks || []).length)
            out.push("Runs " + p.hooks.map(h => list.events[h] || h).join(", "));
        if ((p.permissions || []).length)
            out.push("May " + p.permissions.join(", "));
        return out;
    }

    // archelon-plugin writes index.json on every change (enable, disable, install, remove).
    FileView {
        path: list.stateDir + "/index.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { list.pluginIndex = JSON.parse(text()); } catch (e) { list.pluginIndex = null; }
            specReader.running = true;
        }
        onLoadFailed: list.pluginIndex = null
    }
    FileView {
        path: list.stateDir + "/state.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { list.stateData = JSON.parse(text()); } catch (e) {} }
    }
    // Each plugin's [settings], from its plugin.toml (your own over installed over built-in,
    // as archelon-plugin finds them).
    Process {
        id: specReader
        command: ["python3", "-I", "-c", list.specScript]
        stdout: StdioCollector {
            onStreamFinished: { try { list.specs = Memo.put("PluginList.specs", JSON.parse(text)); } catch (e) {} }
        }
    }
    readonly property string specScript: "import json, os, pathlib, tomllib\n"
        + "h = pathlib.Path.home()\n"
        + "out = {}\n"
        + "for base in (os.environ.get('ARCHELON_PLUGIN_SYSTEM_DIR', '/usr/share/archelon/plugins'), h / '.local/share/archelon-plugins/installed', h / '.config/archelon/plugins'):\n"
        + "    b = pathlib.Path(base)\n"
        + "    if not b.is_dir():\n"
        + "        continue\n"
        + "    for d in sorted(b.iterdir()):\n"
        + "        try:\n"
        + "            m = tomllib.loads((d / 'plugin.toml').read_text())\n"
        + "        except Exception:\n"
        + "            continue\n"
        + "        s = m.get('settings', {})\n"
        + "        out[m.get('id', d.name)] = {k: v for k, v in s.items() if isinstance(v, dict)} if isinstance(s, dict) else {}\n"
        + "print(json.dumps(out))\n"
    Note {
        visible: !list.pluginIndex
        ui: list.ui
        text: "No plugin list yet. It appears after archelon-plugin rebuild (it runs at login)."
    }
    Repeater {
        model: list.plugins
        Column {
            id: pl
            required property var modelData
            required property int index
            readonly property bool broken: !!modelData.error
            readonly property bool open: list.openId === modelData.id
            readonly property bool hasPage: (modelData.settingsPage || []).length > 0
            readonly property var settings: hasPage ? [] : list.settingsOf(modelData.id)
            width: list.width

            Line {
                ui: list.ui
                first: pl.index === 0
                icon: pl.broken ? "error" : pl.modelData.enabled ? "extension" : "extension_off"
                title: pl.modelData.name || pl.modelData.id
                detail: pl.broken ? pl.modelData.error
                      : pl.modelData.enabled ? (pl.modelData.description || "")
                      : pl.modelData.why && pl.modelData.why !== "disabled" ? "Off: " + pl.modelData.why : "Off"
                active: !!pl.modelData.enabled
                buttons: [{ icon: pl.open ? "expand_less" : "expand_more", key: "more" }]
                onClicked: list.toggle(pl.modelData.id)
                onPressed: list.toggle(pl.modelData.id)
            }
            Column {
                visible: pl.open
                width: parent.width
                Option {
                    visible: !pl.broken
                    ui: list.ui
                    indent: 54
                    label: "On"
                    detail: (pl.modelData.kind === "yours" ? "Yours" : pl.modelData.kind === "installed" ? "Installed" : "Built in")
                            + (pl.modelData.version ? " · " + pl.modelData.version : "")
                    Toggle {
                        ui: list.ui
                        checked: !pl.modelData.disabled
                        onToggled: on => Quickshell.execDetached(["archelon-plugin", on ? "enable" : "disable", pl.modelData.id])
                    }
                }
                Option {
                    visible: pl.hasPage && !!pl.modelData.enabled
                    ui: list.ui
                    indent: 54
                    label: "Its settings"
                    detail: "Its own page"
                    Pill {
                        ui: list.ui
                        label: "Open"
                        onClicked: if (list.controller) list.controller.page = PluginJs.pageId(pl.modelData.id)
                    }
                }
                Repeater {
                    model: pl.settings
                    Column {
                        id: st
                        required property var modelData
                        readonly property var spec: modelData.spec
                        readonly property var current: list.value(pl.modelData.id, modelData.name, spec)
                        readonly property string label: spec.label || modelData.name.replace(/_/g, " ")
                        width: pl.width
                        Option {
                            visible: st.spec.type === "bool"
                            ui: list.ui
                            indent: 54
                            label: st.label
                            Toggle {
                                ui: list.ui
                                checked: !!st.current
                                onToggled: on => list.setSetting(pl.modelData.id, st.modelData.name, st.spec, on)
                            }
                        }
                        Option {
                            visible: st.spec.type === "int" || st.spec.type === "float"
                            ui: list.ui
                            indent: 54
                            label: st.label
                            Stepper {
                                ui: list.ui
                                value: Number(st.current) || 0
                                min: st.spec.min === undefined ? -1e9 : st.spec.min
                                max: st.spec.max === undefined ? 1e9 : st.spec.max
                                step: st.spec.type === "int" ? 1 : 0.1
                                format: v => st.spec.type === "int" ? String(Math.round(v)) : Number(v).toFixed(1)
                                onChanged: v => list.setSetting(pl.modelData.id, st.modelData.name, st.spec, v)
                            }
                        }
                        Choices {
                            visible: st.spec.type === "choice"
                            ui: list.ui
                            indent: 54
                            label: st.label
                            options: (st.spec.choices || []).map(c => [c, c])
                            value: st.current
                            onChosen: v => list.setSetting(pl.modelData.id, st.modelData.name, st.spec, v)
                        }
                        Option {
                            visible: st.spec.type === "string"
                            ui: list.ui
                            indent: 54
                            label: st.label
                            Field {
                                ui: list.ui
                                width: 240
                                text: String(st.current === undefined ? "" : st.current)
                                commitOnBlur: true
                                onAccepted: t => { if (t !== String(st.current)) list.setSetting(pl.modelData.id, st.modelData.name, st.spec, t); }
                            }
                        }
                    }
                }
                Repeater {
                    model: pl.broken ? [] : list.about(pl.modelData)
                    Note {
                        required property string modelData
                        ui: list.ui
                        x: 36
                        width: pl.width - 36
                        text: modelData
                    }
                }
                Option {
                    visible: pl.modelData.kind !== "built-in"
                    ui: list.ui
                    indent: 54
                    label: list.armed === pl.modelData.id ? "Press again to remove " + (pl.modelData.name || pl.modelData.id) : (pl.modelData.source || "")
                    Row {
                        spacing: 6
                        Pill {
                            visible: pl.modelData.kind === "installed"
                            ui: list.ui
                            label: "Update"
                            onClicked: list.terminal("Update " + (pl.modelData.name || pl.modelData.id), ["archelon-plugin", "update", pl.modelData.id])
                        }
                        Pill {
                            visible: pl.modelData.kind === "yours"
                            ui: list.ui
                            label: "Publish…"
                            onClicked: list.terminal("Publish " + (pl.modelData.name || pl.modelData.id), ["archelon-plugin", "publish", pl.modelData.id])
                        }
                        Pill {
                            ui: list.ui
                            label: "Remove"
                            danger: true
                            onClicked: {
                                if (list.armed !== pl.modelData.id)
                                    return list.armed = pl.modelData.id;
                                Memo.put("PluginList.open", "");
                                Quickshell.execDetached(["archelon-plugin", "remove", "--yes", pl.modelData.id]);
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- more: the curated list, and making one ----------------------------------------
    Line {
        visible: list.catalog.length > 0
        ui: list.ui
        icon: "storefront"
        title: "More plugins"
        detail: list.catalog.length + " to install"
        buttons: [{ icon: list.openId === "more" ? "expand_less" : "expand_more", key: "more" }]
        onClicked: list.toggle("more")
        onPressed: list.toggle("more")
    }
    Repeater {
        model: list.openId === "more" ? list.catalog : []
        Line {
            required property var modelData
            ui: list.ui
            icon: "download"
            title: modelData.name || modelData.id
            detail: modelData.description || modelData.source
            buttons: [{ label: "Install…", key: "install" }]
            onPressed: list.terminal("Install " + (modelData.name || modelData.id), ["archelon-plugin", "install", modelData.source])
        }
    }
    Line {
        ui: list.ui
        icon: "auto_awesome"
        title: "Create a plugin"
        detail: "Say what you want; an agent builds it"
        onClicked: list.toggle("create")
    }
    Item {
        visible: list.openId === "create"
        width: list.width
        height: 52
        Field {
            id: ideaField
            x: 54
            width: parent.width - 54 - 18 - blank.width - 8
            anchors.verticalCenter: parent.verticalCenter
            ui: list.ui
            text: list.idea
            placeholder: "Describe the plugin you want, then press Enter"
            onEdited: t => list.idea = t
            onAccepted: t => {
                if (!t.trim())
                    return;
                // On to Beacon's "Build it with": choose the agent; it asks for the name.
                if (PopoutService.archelonBeacon) {
                    list.controller.hide();
                    PopoutService.archelonBeacon.showPluginBuild(t.trim());
                } else {
                    Quickshell.execDetached(["archelon-plugin-create", t.trim()]);
                }
                list.idea = "";
                list.openId = Memo.put("PluginList.open", "");
            }
        }
        Pill {
            id: blank
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            ui: list.ui
            label: "Start blank"
            onClicked: list.terminal("New plugin", ["archelon-plugin-create", "--blank"].concat(list.idea.trim() ? [list.idea.trim()] : []))
        }
    }
}
