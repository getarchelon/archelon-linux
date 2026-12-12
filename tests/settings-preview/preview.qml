// Renders Archelon Settings' view to PNGs, offscreen, with made-up values:
//   tests/settings-preview/run.sh [schema.js] -> tests/settings-preview/out/*.png
import QtQuick
import QtQuick.Window
import "../../shell/src/Modules/ArchelonSettings"
import "../../shell/src/Modules/ArchelonSettings/settings.js" as S
import "schema.js" as Schema
import "../../shell/src/Common/settings/SettingsSpec.js" as SettingsSpec
import "../../shell/src/Common/settings/SessionSpec.js" as SessionSpec

Window {
    id: win
    width: 1080; height: 760; visible: true
    color: "#0b0809"

    property var values: ({
        "cmd:theme": "crimson", "cmd:mode": "dark", "cmd:style": "agent", cornerRadius: 10, blurEnabled: true,
        panelTransparency: 0.85, fontScale: 1, fontFamily: "", animationSpeed: 2, m3ElevationEnabled: true,
        m3ElevationOpacity: 60, cursorColor: "#e11d48", "session:doNotDisturb": false, notificationPopupPosition: 0,
        notificationTimeoutNormal: 5000, notificationFocusedMonitor: false, notificationHistoryEnabled: true,
        notificationHistoryMax: 50
    })
    // Made-up values first, then the shell's own defaults.
    function get(k) {
        if (k in values)
            return values[k];
        const i = k.indexOf(":");
        const store = i < 0 ? "settings" : k.slice(0, i), name = i < 0 ? k : k.slice(i + 1);
        const def = spec => spec && spec[name] ? spec[name].def : undefined;
        if (store === "settings") return def(SettingsSpec.SPEC);
        if (store === "session") return def(SessionSpec.SPEC);
        if (store === "bar") { const b = (SettingsSpec.SPEC.barConfigs.def || [])[0] || {}; return b[name]; }
        if (store === "cmd") return ({ hasBattery: true, greeterAvailable: false, autoUpdate: true, networkPreference: "auto" })[name];
        return undefined;
    }
    property string section: "appearance"
    property string page: ""
    readonly property var sec: S.sectionById(Schema.SECTIONS, section)
    readonly property var index: S.searchIndex(Schema.SECTIONS)

    FontLoader { id: icons; source: "file://" + Qt.application.arguments[Qt.application.arguments.length - 2] }
    FontLoader { id: sans; source: "file://" + Qt.application.arguments[Qt.application.arguments.length - 1] }

    ArchelonSettingsView {
        id: view
        anchors.fill: parent
        anchors.margins: 50
        font: sans.name
        iconFont: icons.name
        windowControls: true   // as the real window has them
        canMinimize: true
        sections: Schema.SECTIONS.map(s => ({ id: s.id, title: s.title, icon: s.icon }))
        current: win.section
        crumbs: win.page ? [win.sec.title, S.pageTitle(win.sec, win.page)] : [win.sec ? win.sec.title : ""]
        blurb: win.page ? "" : (win.sec ? (win.sec.blurb || "") : "")
        cardsIn: S.cards(win.sec, win.page, k => win.get(k))
        getter: k => win.get(k)
        onSearched: text => results = S.search(win.index, text)
        onSetValue: (key, value) => { const v = Object.assign({}, win.values); v[key] = value; win.values = v; }
        onPick: id => { win.section = id; win.page = ""; }
        onOpenPage: p => win.page = p
        onBack: win.page = ""
    }

    // The shots: a state, then a picture of it.
    property var steps: [
        ["appearance", () => {}],
        ["appearance-focus", () => { view.moveFocus(4); }],
        ["appearance-advanced", () => { view.focusIndex = 0; win.page = "advanced"; }],
        ["notifications", () => { win.page = ""; win.section = "notifications"; }],
        ["notifications-menu", () => { view.focusIndex = 1; view.openMenu = 2; }],
        ["notifications-confirm", () => { view.openMenu = -1; view.armed = 9; view.focusIndex = 7; }],
        ["security", () => { view.armed = -1; view.focusIndex = 0; win.section = "security"; }],
        ["system", () => { win.section = "system"; }],
        ["search", () => { view.armed = -1; view.query = "dark"; }],
        ["search-2", () => { view.query = "notif"; }]
    ]
    // With the real schema: every section's page, then every sub-page.
    Component.onCompleted: {
        if (Schema.SECTIONS.length < 14 || Schema.SECTIONS[0].rows.length < 3)
            return;
        const out = [];
        for (const sec of Schema.SECTIONS) {
            out.push(["s-" + sec.id, () => { view.query = ""; win.section = sec.id; win.page = ""; }]);
            for (const p in (sec.pages || {}))
                out.push(["s-" + sec.id + "-" + p, () => { win.section = sec.id; win.page = p; }]);
        }
        out.push(["search-dnd", () => { win.page = ""; view.query = "dnd"; }]);
        out.push(["search-gaps", () => { view.query = "gaps"; }]);
        steps = out;
    }
    property int step: 0
    Timer {
        interval: 250; running: true; repeat: true
        property bool shoot: false
        onTriggered: {
            if (!shoot) {
                if (win.step >= win.steps.length) { Qt.quit(); return; }
                win.steps[win.step][1]();
                shoot = true;
                return;
            }
            const name = win.steps[win.step][0];
            win.contentItem.grabToImage(r => r.saveToFile("out/" + name + ".png"));
            win.step++;
            shoot = false;
        }
    }
}
