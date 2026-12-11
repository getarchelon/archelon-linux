// Beacon's view: a click on a row activates that row (an action, a "try" row); the
// Developer page shows its chips and each app's state.
// Run: QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/tst_beacon.qml
import QtQuick
import QtTest
import "../shell/src/Modules/Beacon"

Item {
    width: 800; height: 900
    property var got: []
    property var hovered: []
    ArchelonBeaconView {
        id: view
        width: 720
        accent: "#e11d48"; surface: "#141012"; text: "#f0dede"; muted: "#9c8b8d"
        font: "Inter"; mono: "JetBrains Mono"; iconFont: "Material Symbols Rounded"; radius: 6
        rows: [
            { type: "header", title: "Archelon" },
            { type: "item", title: "Theme: Crimson", subtitle: "Recolour everything", icon: "palette", tag: "plugin", hint: "run", kind: "action" },
            { type: "item", title: "Theme: Ocean", subtitle: "Recolour everything", icon: "palette", tag: "plugin", hint: "run", kind: "action" },
            { type: "try", title: "theme ocean", icon: "lightbulb", tag: "", hint: "try it", kind: "try" }
        ]
        selected: 1
        onActivate: (row, modifiers) => got.push(row)
        onHoveredRow: row => hovered.push(row)
    }
    property var devGot: []
    // Developer › Install, as beacon.js's devRows makes it.
    ArchelonBeaconView {
        id: devView
        y: 360
        width: 720
        accent: "#e11d48"; surface: "#141012"; text: "#f0dede"; muted: "#9c8b8d"
        font: "Inter"; mono: "JetBrains Mono"; iconFont: "Material Symbols Rounded"; radius: 6
        chips: ["Developer", "Install"]
        rows: [
            { type: "header", title: "Recommended" },
            { type: "item", title: "Install all recommended", subtitle: "Go, Rust", icon: "download_for_offline", tag: "2", hint: "↵ install", kind: "action" },
            { type: "header", title: "Editors · 2" },
            { type: "item", title: "Zed", subtitle: "A fast editor", icon: "edit_note", tag: "installed", hint: "↵ twice: reinstall", kind: "action", confirm: true },
            { type: "item", title: "Go", subtitle: "The Go toolchain", icon: "speed", tag: "install", hint: "↵ install", kind: "action" }
        ]
        selected: 1
        onActivate: (row, modifiers) => devGot.push(row)
    }
    function findText(item, t) {
        if (item.text === t) return item;
        for (const ch of item.children) { const r = findText(ch, t); if (r) return r; }
        if (item.contentItem) { const r = findText(item.contentItem, t); if (r) return r; }
        return null;
    }
    TestCase {
        name: "Beacon"
        when: windowShown
        function test_click_runs_the_row() {
            wait(300);
            const label = findText(view, "Theme: Ocean");
            verify(label !== null, "the row is drawn");
            mouseMove(label, 5, 5);
            wait(50);
            mouseClick(label, 5, 5);
            wait(100);
            compare(JSON.stringify(got), "[2]", "a click activates the row under it");
            const t = findText(view, "theme ocean");
            mouseClick(t, 5, 5);
            wait(100);
            compare(JSON.stringify(got), "[2,3]", "and a try row");
        }
        function test_developer_page() {
            wait(300);
            verify(findText(devView, "Developer  ›") !== null, "the Developer chip");
            verify(findText(devView, "Install  ›") !== null, "then Install");
            verify(findText(devView, "installed") !== null, "an installed app says so");
            verify(findText(devView, "install") !== null, "a missing one says Install");
            const go = findText(devView, "Go");
            verify(go !== null, "the app is drawn");
            mouseClick(go, 5, 5);
            wait(100);
            compare(JSON.stringify(devGot), "[4]", "a click installs that app");
        }
    }
}
