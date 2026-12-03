.pragma library
// Archelon Dock's thinking: what is in it, what a click does, when it shows. No QML here,
// so tests/dock.mjs runs it in Node.

// What a new dock starts with: the first installed app of each kind (desktop entry ids).
var STARTERS = [
    ["google-chrome", "firefox", "org.mozilla.firefox", "chromium", "brave-browser", "zen", "vivaldi-stable"],
    ["foot", "com.mitchellh.ghostty", "kitty", "Alacritty", "org.wezfurlong.wezterm"],
    ["org.archelon.Files", "com.system76.CosmicFiles", "org.gnome.Nautilus", "org.kde.dolphin", "thunar", "nemo"]
];

// An app's id as it is compared: a window's app id, a desktop entry's id and a pin may
// differ in case or carry ".desktop".
function key(id) {
    return String(id || "").replace(/\.desktop$/i, "").toLowerCase();
}

function starters(installed) {
    const pins = [];
    for (const kind of STARTERS) {
        const found = kind.find(id => installed(id));
        if (found)
            pins.push(found);
    }
    return pins;
}

// The pins in use: what was saved (an empty list is a choice: nothing pinned), else the starters.
function pins(saved, installed) {
    return Array.isArray(saved) ? saved.filter(id => !!id) : starters(installed);
}

// The dock's row: pins in their order, then open apps that aren't pinned, in the order
// their first window opened. windows: [{ app, focused, minimized }], app being the id its pin
// would have. Each: { id, pinned, windows: [indexes into windows], minimized: how many of
// them are minimised, focused, first } ("first": the first app after the pins, where the
// divider goes).
function items(pinned, windows) {
    const row = [], byKey = {};
    for (const id of pinned || []) {
        const k = key(id);
        if (!k || byKey[k])
            continue;
        byKey[k] = { id: id, pinned: true, windows: [], minimized: 0, focused: false, first: false };
        row.push(byKey[k]);
    }
    const pinnedCount = row.length;
    (windows || []).forEach((w, i) => {
        const k = key(w && w.app);
        if (!k)
            return;
        if (!byKey[k]) {
            byKey[k] = { id: w.app, pinned: false, windows: [], minimized: 0, focused: false, first: false };
            row.push(byKey[k]);
        }
        byKey[k].windows.push(i);
        if (w.minimized)
            byKey[k].minimized++;
        if (w.focused)
            byKey[k].focused = true;
    });
    if (pinnedCount > 0 && row.length > pinnedCount)
        row[pinnedCount].first = true;
    return row;
}

// A click on an app: { launch: true }, { focus: index into windows } or { restore: index }.
// Nothing open: start it. Open but not in front: bring its window forward. Already in
// front with more windows: the next one. Only minimised windows: bring the last one
// minimised back (a minimised window is never just focused: it would stay hidden).
function click(item, windows) {
    if (!item || item.windows.length === 0)
        return { launch: true };
    const shown = item.windows.filter(i => windows[i] && !windows[i].minimized);
    if (shown.length === 0)
        return { restore: item.windows[item.windows.length - 1] };
    const at = shown.findIndex(i => windows[i].focused);
    if (at < 0)
        return { focus: shown[0] };
    return { focus: shown[(at + 1) % shown.length] };
}

// The right-click menu's rows for an app: [{ action, label }].
function menu(item) {
    if (!item)
        return [];
    const n = item.windows.length;
    const rows = [{ action: "new", label: n > 0 ? "New window" : "Open" }];
    if (item.minimized > 0)
        rows.push({ action: "restore", label: item.minimized > 1 ? "Show all " + item.minimized + " minimised" : "Show minimised window" });
    rows.push(item.pinned ? { action: "unpin", label: "Remove from Dock" } : { action: "pin", label: "Keep in Dock" });
    if (n > 0)
        rows.push({ action: "close", label: n > 1 ? "Close all " + n + " windows" : "Close" });
    return rows;
}

function pin(pinned, id) {
    return (pinned || []).some(p => key(p) === key(id)) ? pinned.slice() : (pinned || []).concat([id]);
}

function unpin(pinned, id) {
    return (pinned || []).filter(p => key(p) !== key(id));
}

// Showing: always on the desktop (Home) and on the Classic desktop (where minimised
// windows live in it); anywhere else only while the pointer is at the bottom edge or on
// it, or its menu is open.
function revealed(s) {
    return !!(s && (s.onDesktop || s.classic || s.hovered || s.menuOpen));
}

// A name for an app with no desktop entry, from its id (com.mitchellh.ghostty: Ghostty).
function tidyName(id) {
    const last = String(id || "").replace(/\.desktop$/i, "").split(".").pop();
    return last.split(/[-_]/).filter(w => w).map(w => w.charAt(0).toUpperCase() + w.slice(1)).join(" ");
}

// Sizes, in px.
function metrics() {
    return {
        icon: 40,      // an app's icon
        cell: 50,      // the square it sits in (the click area)
        pad: 7,        // around the row, inside the panel
        gap: 4,        // between cells
        margin: 8,     // under the panel, to the screen's edge
        mark: 4,       // the open-app dot under an icon
        edge: 2,       // the strip at the screen's edge that brings a hidden dock up
        text: 13,
        row: 30,       // a menu row
        menuWidth: 200,
        lift: 8        // between the panel and its label or menu
    };
}

function panelHeight(m) { return m.cell + 2 * m.pad; }
function panelWidth(m, count, divider) {
    return 2 * m.pad + count * m.cell + Math.max(0, count - 1) * m.gap + (divider ? 2 * m.pad + 1 : 0);
}
// Room above the panel for the label or the tallest menu (four rows).
function headroom(m) { return m.lift + 4 * m.row + 2 * m.pad; }
// What the Classic desktop keeps clear for it at the bottom, so a maximised window ends
// above it.
function reserved(m) { return panelHeight(m) + m.margin; }
