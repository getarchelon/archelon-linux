#!/usr/bin/env bash
# Archelon's default desktop widgets (system/usr/local/bin/archelon-widgets defaults) and
# where the shell puts them the first time it shows them (columnSpotInOrder in
# shell/src/Common/WidgetPlacement.js, the code DesktopWidgetGeometry.freeSpot runs).
# For screens 768, 800, 1080 and 1440 px tall: no two cards overlap or touch, all are on
# the screen, in list order, 16px apart. Nothing outside a temp folder is touched.
# Run: tests/archelon-widgets.sh
set -uo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
export HOME=$TMP/home XDG_CONFIG_HOME=$TMP/home/.config XDG_STATE_HOME=$TMP/home/.local/state
mkdir -p "$HOME"
w=$root/system/usr/local/bin/archelon-widgets
settings=$XDG_CONFIG_HOME/dms/settings.json session=$XDG_STATE_HOME/dms/session.json
fails=0; count=0
expect() {
  count=$((count + 1))
  if [[ $2 == "$3" ]]; then echo "  ok    $1"; else fails=$((fails + 1)); printf '  FAIL  %s\n        got:  %s\n        want: %s\n' "$1" "$2" "$3"; fi
}

echo "== defaults on a fresh desktop"
expect "adds four" "$("$w" defaults)" "archelon-widgets: added 4 widgets"
expect "clock, weather, calendar, agent usage, in that order" \
  "$(python3 -c 'import json,sys; print(" ".join(i["widgetType"] for i in json.load(open(sys.argv[1]))["desktopWidgetInstances"]))' "$settings")" \
  "archelonClock archelonWeather archelonCalendar archelonAgentUsage"
expect "each has a synced size, anchored right, but no place yet" \
  "$(python3 -c 'import json,sys
s = json.load(open(sys.argv[1]))
ids = [i["id"] for i in json.load(open(sys.argv[2]))["desktopWidgetInstances"]]
print(" ".join("%s:%sx%s:%s:%s" % (list(p), p["_synced"]["width"], p["_synced"]["height"], p["_synced"]["anchorX"], "x" in p["_synced"] or "y" in p["_synced"])
               for p in (s["desktopWidgetInstancePositions"][i] for i in ids)))' "$session" "$settings")" \
  "['_synced']:340x150:end:False ['_synced']:340x140:end:False ['_synced']:340x262:end:False ['_synced']:340x228:end:False"
# A size under the widget's minWidth/minHeight draws bigger than saved, and the placing
# goes by saved sizes.
expect "no saved size is below what the widget draws at" \
  "$(python3 -c 'import json,re,sys
s = json.load(open(sys.argv[1]))["desktopWidgetInstancePositions"]
small = []
for i in json.load(open(sys.argv[2]))["desktopWidgetInstances"]:
    qml = open("%s/Archelon%sWidget.qml" % (sys.argv[3], i["widgetType"][len("archelon"):])).read()
    mins = {k: float(re.search(r"property real %s: (\d+)" % k, qml).group(1)) for k in ("minWidth", "minHeight")}
    p = s[i["id"]]["_synced"]
    if p["width"] < mins["minWidth"] or p["height"] < mins["minHeight"]:
        small.append(i["name"])
print(" ".join(small) or "none")' "$session" "$settings" "$root/shell/src/Modules/BuiltinDesktopPlugins")" \
  "none"

echo "== where the shell puts them"
# Each widget, as it loads, takes freeSpot's answer and keeps it. The shell creates them
# in reverse list order, and plugins load when they load, so try several orders.
cat >"$TMP/place.js" <<'JS'
const fs = require("fs");
const [lib, settingsFile, sessionFile] = process.argv.slice(2);
const P = new Function(fs.readFileSync(lib, "utf8").replace(/^\.pragma library\n/, "") + "\nreturn { columnSpot, columnSpotInOrder, COLUMN };")();
const instances = JSON.parse(fs.readFileSync(settingsFile)).desktopWidgetInstances;
const stored = JSON.parse(fs.readFileSync(sessionFile)).desktopWidgetInstancePositions;
const size = id => ({ w: stored[id]._synced.width, h: stored[id]._synced.height });

// What DesktopWidgetGeometry.otherWidgets + freeSpot do for one widget, given what's placed.
function place(placed, list, id, W, H) {
  const rects = [], pending = [];
  let ahead = true;
  for (const inst of list) {
    if (inst.id === id) { ahead = false; continue; }
    if (placed[inst.id]) rects.push(placed[inst.id]);
    else if (ahead) pending.push(size(inst.id));
  }
  const { w, h } = size(id);
  const s = P.columnSpotInOrder(W, H, w, h, rects, pending);
  // Stored as a fraction of the screen (synced), read back as pixels: a hair off.
  return { x: s.x, y: (s.y / H) * H, w, h };
}
function layout(order, W, H) {
  const placed = {};
  for (const i of order) placed[instances[i].id] = place(placed, instances, instances[i].id, W, H);
  return instances.map(inst => placed[inst.id]);
}
const touch = (a, b, gap) => a.x < b.x + b.w + gap && b.x < a.x + a.w + gap && a.y < b.y + b.h + gap && b.y < a.y + a.h + gap;
const orders = [[0, 1, 2, 3], [3, 2, 1, 0], [2, 0, 3, 1], [1, 3, 0, 2]];
const { margin, top, gap } = P.COLUMN;
const r = v => Math.round(v * 1000) / 1000;
for (const [W, H] of [[1366, 768], [1280, 800], [1920, 1080], [2560, 1440]]) {
  const rects = layout(orders[0], W, H);
  const say = (what, ok) => console.log(`${H}|${what}|${ok}`);
  say("any load order gives the same column", orders.every(o => JSON.stringify(layout(o, W, H)) === JSON.stringify(rects)));
  say("no two overlap, or come closer than the gap", rects.every((a, i) => rects.every((b, j) => i === j || !touch(a, b, gap - 0.5))));
  say("all on the screen, inside the margins, below the bar",
      rects.every(a => a.x >= margin && a.x + a.w <= W - margin + 0.5 && a.y >= top - 0.5 && a.y + a.h <= H - margin + 0.5));
  // Down each column in list order, the first at the top, the rest 16px apart.
  const cols = [...new Set(rects.map(a => a.x))].sort((a, b) => b - a);
  const even = cols.every(x => {
    const col = rects.filter(a => a.x === x);
    return r(col[0].y) === top && col.every((a, i) => i === 0 || r(a.y - (col[i - 1].y + col[i - 1].h)) === gap);
  });
  say("each column starts at the top with 16px gaps, in list order", even);
  say("first column 32px from the right, the next one card + 16px left of it",
      cols.every((x, i) => r(x) === W - margin - 340 * (i + 1) - gap * i));
  console.log(`${H}|columns|${cols.length}`);
  console.log(`${H}|rects|${rects.map(a => `${r(a.x)},${r(a.y)} ${a.w}x${a.h}`).join("; ")}`);
  // Later the person makes the calendar taller, then adds a widget: it goes clear of all
  // of them at their saved sizes, including the bigger one.
  const placed = Object.fromEntries(instances.map((inst, i) => [inst.id, rects[i]]));
  const cal = placed[instances[2].id];
  placed[instances[2].id] = { ...cal, h: Math.min(cal.h + 120, H - cal.y - margin) };
  const more = [...instances, { id: "new" }];
  stored.new = { _synced: { width: 340, height: 300 } };
  const added = place(placed, more, "new", W, H);
  const all = Object.values(placed);
  say("a widget added later clears them all, the resized one too", all.every(b => !touch(added, b, gap - 0.5)) && added.x >= 0 && added.y + added.h <= H);
}
JS
out=$(node "$TMP/place.js" "$root/shell/src/Common/WidgetPlacement.js" "$settings" "$session")
while IFS='|' read -r h what ok; do
  case $what in
    rects) echo "        $h: $ok" ;;
    columns) expect "$h px tall: columns" "$ok" "$([[ $h -lt 900 ]] && echo 2 || echo 1)" ;;
    *) expect "$h px tall: $what" "$ok" "true" ;;
  esac
done <<<"$out"

echo "== a desktop that already has widgets is left alone"
before=$(cat "$settings" "$session" | shasum)
expect "says so" "$("$w" defaults)" "archelon-widgets: already has desktop widgets, left as they are"
expect "touches nothing" "$(cat "$settings" "$session" | shasum)" "$before"

echo
if ((fails)); then echo "$fails of $count failed"; exit 1; fi
echo "all $count passed"
