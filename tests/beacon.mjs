// The Beacon's thinking (shell/src/Modules/Beacon/beacon.js), run in
// Node: the same file the shell loads, minus its `.pragma library` line.
// Run: node tests/beacon.mjs (from the repo root)
import { readFileSync } from "node:fs";

const src = readFileSync("shell/src/Modules/Beacon/beacon.js", "utf8").replace(/^\.pragma library\n/, "");
const Sp = new Function(src + "\nreturn { score, best, calc, convert, currency, colour, dates, answer, actions, rank, formatNumber, categoryOf, groupApps, scopeTyped, scopeSuggest, appCategories, pluginRows, pluginActions, pluginPageName, devRows, devEntry, SCOPES };")();

let fails = 0, count = 0;
function expect(label, got, want) {
  count++;
  const ok = JSON.stringify(got) === JSON.stringify(want);
  if (ok) console.log("  ok    " + label);
  else { fails++; console.log(`  FAIL  ${label}\n        got:  ${JSON.stringify(got)}\n        want: ${JSON.stringify(want)}`); }
}
const text = r => (r ? r.text : null);

console.log("== calculator");
expect("2 + 2", text(Sp.calc("2 + 2")), "4");
expect("precedence: 2 + 3 * 4", text(Sp.calc("2 + 3 * 4")), "14");
expect("brackets: (2 + 3) * 4", text(Sp.calc("(2 + 3) * 4")), "20");
expect("powers are right-associative: 2^3^2", text(Sp.calc("2^3^2")), "512");
expect("unary minus: -3^2 is -9", text(Sp.calc("-3^2")), "-9");
expect("× and ÷", text(Sp.calc("6 × 7 ÷ 2")), "21");
expect("percent of: 20% of 150", text(Sp.calc("20% of 150")), "30");
expect("implicit: 2(3+4)", text(Sp.calc("2(3+4)")), "14");
expect("sqrt 16 + pi", text(Sp.calc("sqrt(16) + pi")), "7.14159265359");
expect("degrees: sin 30", text(Sp.calc("sin(30)")), "0.5");
expect("big numbers get commas", text(Sp.calc("1000 * 1000")), "1,000,000");
expect("decimals: 0.1 + 0.2", text(Sp.calc("0.1 + 0.2")), "0.3");
expect("a trailing = is fine", text(Sp.calc("7 * 6 =")), "42");
expect("just a number isn't a sum", Sp.calc("42"), null);
expect("words aren't sums", Sp.calc("firefox"), null);
expect("a version isn't a sum", Sp.calc("v2.1"), null);
expect("divide by zero: no answer", Sp.calc("1/0"), null);
expect("unbalanced junk: no answer", Sp.calc("2 + * 3"), null);

console.log("== units");
expect("5 km in mi", text(Sp.convert("5 km in mi")), "3.10685596119 mi");
expect("100 f to c", text(Sp.convert("100 f to c")), "37.7777777778 °C");
expect("0 c in f", text(Sp.convert("0 c in f")), "32 °F");
expect("10 kg lb (no 'in')", text(Sp.convert("10 kg lb")), "22.0462262185 lb");
expect("1 gib in mb", text(Sp.convert("1 gib in mb")), "1,073.741824 mb");
expect("90 minutes in hours", text(Sp.convert("90 minutes in hours")), "1.5 hours");
expect("60 mph in km/h", text(Sp.convert("60 mph in km/h")), "96.56064 km/h");
expect("different kinds don't convert", Sp.convert("5 km in kg"), null);
expect("not a conversion", Sp.convert("make the gaps smaller"), null);

console.log("== currency");
const rates = { base: "EUR", date: "2026-11-27", rates: { USD: 1.05, GBP: 0.85, JPY: 160 } };
expect("20 eur in usd", text(Sp.currency("20 eur in usd", rates)), "21.00 USD");
expect("£50 in $", text(Sp.currency("£50 in $", rates)), "61.76 USD");
expect("100 dollars in yen", text(Sp.currency("100 dollars in yen", rates)), "15,238.10 JPY");
expect("says which day's rates", Sp.currency("1 usd in gbp", rates).detail, "1.00 USD · rates of 2026-11-27");
expect("unknown currency: nothing", Sp.currency("5 xyz in usd", rates), null);
expect("no rates yet: nothing", Sp.currency("5 usd in eur", null), null);

console.log("== colours");
expect("#e11d48", Sp.colour("#e11d48").detail, "rgb(225, 29, 72) · hsl(347 77% 50%)");
expect("#fff (short)", text(Sp.colour("#fff")), "#ffffff");
expect("rgb(0, 128, 255)", text(Sp.colour("rgb(0, 128, 255)")), "#0080ff");
expect("hsl(120 100% 25%)", text(Sp.colour("hsl(120 100% 25%)")), "#008000");
expect("a plain word isn't a colour", Sp.colour("beef"), null);

console.log("== dates");
const now = new Date(2026, 10, 30, 2, 30);   // Mon 30 Nov 2026
expect("days until 25 dec", text(Sp.dates("days until 25 dec", now)), "25 days");
expect("  and says when", Sp.dates("days until 25 dec", now).detail, "until Fri 25 Dec 2026");
expect("how long until christmas", text(Sp.dates("how long until christmas", now)), "25 days");
expect("until a date that has passed: next year's", Sp.dates("days until 1 jan", now).detail, "until Fri 1 Jan 2027");
expect("days since 2026-01-01", text(Sp.dates("days since 2026-01-01", now)), "333 days");
expect("tomorrow is 1 day", text(Sp.dates("days until 1 dec", now)), "1 day");
expect("not a date question", Sp.dates("days of thunder", now), null);

console.log("== answers pick the right kind");
expect("a sum", Sp.answer("12*12", rates, now).kind, "calc");
expect("a conversion", Sp.answer("3 ft in cm", rates, now).kind, "convert");
expect("money", Sp.answer("10 gbp in eur", rates, now).kind, "currency");
expect("a colour", Sp.answer("#3b82f6", rates, now).kind, "colour");
expect("a date", Sp.answer("days until halloween", rates, now).kind, "date");
expect("an app name: no answer", Sp.answer("ghostty", rates, now), null);

console.log("== matching");
expect("exact beats prefix", Sp.score("files", "Files") > Sp.score("files", "Files and folders"), true);
expect("prefix beats a word inside", Sp.score("fire", "Firefox") > Sp.score("fire", "Bonfire Tool"), true);
expect("a word start beats a middle", Sp.score("code", "Visual Studio Code") > Sp.score("code", "Barcode Reader"), true);
expect("initials: vsc", Sp.score("vsc", "Visual Studio Code") >= 700, true);
expect("fuzzy: ghst finds Ghostty", Sp.score("ghst", "Ghostty") > 0, true);
expect("letters out of order: no match", Sp.score("tsohg", "Ghostty"), 0);
expect("accents don't matter", Sp.score("cafe", "Café") >= 900, true);
expect("punctuation doesn't matter: theme ocean", Sp.score("theme ocean", "Theme: Ocean"), 1000);
expect("keywords find things too", Sp.best("pacman", "Update Archelon", ["pacman"]) > 0, true);

console.log("== actions");
const core = Sp.actions();
expect("every action has an id, title and something to run", core.every(a => a.id && a.title && (a.run || a.hypr)), true);
expect("ids are unique", new Set(core.map(a => a.id)).size, core.length);
expect("the core actions stay in Beacon", ["home", "update", "settings"].every(id => core.some(a => a.id === id)), true);
expect("themes, capture and power are plugins now", core.some(a => /^(theme-|style-|shot-|rec-|poweroff)/.test(a.id)), false);
// For ranking: the core plus what the built-in plugins add, as Beacon sees them.
const acts = core.concat(["crimson", "ember", "amber", "ocean", "violet", "mono"].map(t => ({
  id: "theme-" + t, title: "Theme: " + t[0].toUpperCase() + t.slice(1), keywords: ["theme", "colour", "color", t] })));

console.log("== ranking");
const r = Sp.rank("explorer", { Apps: [{ title: "Ocean Explorer" }], Archelon: acts, Files: [{ title: "notes.txt" }] });
expect("an exact keyword wins: \"ocean\" is the Ocean theme",
       Sp.rank("ocean", { Apps: [{ title: "Ocean Explorer" }], Archelon: acts }).top.title, "Theme: Ocean");
expect("best group first", r.groups[0].name, "Apps");
expect("top hit is the best of all", r.top.title, "Ocean Explorer");
expect("groups without a match are left out", r.groups.some(g => g.name === "Files"), false);
expect("matched elsewhere (minScore): kept though the title doesn't match",
       Sp.rank("brightness", { Settings: [{ title: "Displays", minScore: 300 }] }).groups.length, 1);
expect("loose fuzzy matches are left out", Sp.rank("make the gaps smaller", { Archelon: acts }).groups.length, 0);
expect("a boost doesn't lift a non-match", Sp.rank("zzzz", { Archelon: [{ title: "Theme: Amber", boost: 80 }] }).groups.length, 0);
expect("a cut per group", Sp.rank("theme", { Archelon: acts }, { Archelon: 2 }).groups[0].items.length, 2);
const r2 = Sp.rank("theme", { Archelon: acts }, 3);
expect("each group cut to `per`", r2.groups[0].items.length, 3);

console.log("== browsing: apps by use, scopes");
const cat = c => Sp.categoryOf(c).name;
expect("VS Code: code", cat(["Development", "IDE", "TextEditor"]), "Code & development");
expect("Chrome: web", cat(["Network", "WebBrowser"]), "Web & chat");
expect("Ghostty: system", cat(["System", "TerminalEmulator"]), "System");
expect("Files: system", cat(["System", "Utility", "FileManager"]), "System");
expect("Evince: documents", cat(["GNOME", "GTK", "Office", "Viewer", "Graphics"]), "Documents & office");
expect("mpv: music & video", cat(["AudioVideo", "Video", "Player"]), "Music & video");
expect("Steam: games, not web", cat(["Network", "FileTransfer", "Game"]), "Games");
expect("Calculator: utilities", cat(["GNOME", "GTK", "Utility", "Calculator"]), "Utilities");
expect("Settings apps: settings", cat(["GTK", "Settings", "DesktopSettings"]), "Settings");
expect("nothing known: other", cat([]), "Other");
const groups = Sp.groupApps([{ name: "zed", categories: ["Development"] }, { name: "Code", categories: ["Development"] }, { name: "x", categories: [] }, { name: "mpv", categories: ["Video"] }]);
expect("groups in order, apps A-Z, Other last", groups.map(g => g.cat.key + ":" + g.apps.map(a => a.name).join("+")), ["dev:Code+zed", "media:mpv", "other:x"]);
expect("Archelon's own entries group together", Sp.categoryOf(Sp.appCategories({ id: "archelon-settings.desktop", categories: ["Settings"] })).name, "Archelon");
expect("listed in an everyday order", Sp.groupApps([{ name: "g", categories: ["Game"] }, { name: "w", categories: ["WebBrowser"] }, { name: "u", id: "archelon-theme" }]).map(g => g.cat.key), ["archelon", "web", "games"]);
expect("'apps ' enters the apps scope", Sp.scopeTyped("apps "), { scope: "apps", rest: "" });
expect("'settings wifi': settings, searching wifi", Sp.scopeTyped("settings wifi"), { scope: "settings", rest: "wifi" });
expect("'apps:code'", Sp.scopeTyped("apps:code"), { scope: "apps", rest: "code" });
expect("'apps' alone isn't a scope yet", Sp.scopeTyped("apps"), null);
expect("'firefox private' isn't a scope", Sp.scopeTyped("firefox private"), null);
expect("'instal' offers apps", Sp.scopeSuggest("instal"), "apps");
expect("'sett' offers settings", Sp.scopeSuggest("sett"), "settings");
expect("'ap' is too short", Sp.scopeSuggest("ap"), "");
expect("'firefox' offers nothing", Sp.scopeSuggest("firefox"), "");

console.log("== plugins");
const idx = {
  entries: [{ id: "plugin-weather-0", plugin: "weather", title: "Weather now", subtitle: "Weather", icon: "cloud",
              keywords: ["forecast", "weather"], run: ["archelon-plugin", "run", "weather", "now"], confirm: false }],
  plugins: [
    { id: "weather", kind: "installed", name: "Weather", version: "1.0.0", description: "The forecast", enabled: true,
      disabled: false, source: "someone/archelon-plugin-weather", permissions: ["show notifications"],
      actions: [{ title: "Weather now", icon: "cloud", run: ["archelon-plugin", "run", "weather", "now"] }],
      shortcuts: ["SUPER + ALT + W"], hooks: [] },
    { id: "mine", kind: "yours", name: "Mine", version: "0.1.0", description: "", enabled: false, why: "needs Archelon >=0.9",
      disabled: false, actions: [], permissions: [], shortcuts: [], hooks: [] },
    { id: "broken", kind: "installed", error: "plugin.toml: bad", enabled: false }
  ],
  catalog: [{ id: "focus", name: "Focus timer", description: "Pomodoro", source: "getarchelon/archelon-plugin-focus", installed: false },
            { id: "weather", name: "Weather", description: "The forecast", source: "x/y", installed: true }]
};
const titles = rows => rows.map(r => r.title);
expect("'plugins ' enters the plugins scope", Sp.scopeTyped("plugins "), { scope: "plugins", rest: "" });
expect("plugin entries join the search", Sp.pluginActions(idx).map(a => [a.title, a.run[2]]), [["Weather now", "weather"]]);
expect("the Plugins page: make, browse, then yours",
       titles(Sp.pluginRows(idx, "", "")),
       ["Make and find", "Create a plugin", "Browse plugins", "Installed · 3", "Weather", "Mine", "broken"]);
expect("...a held-back plugin says why", Sp.pluginRows(idx, "", "").find(r => r.title === "Mine").subtitle, "needs Archelon >=0.9");
expect("...a broken one shows its error", Sp.pluginRows(idx, "", "").find(r => r.title === "broken").subtitle, "plugin.toml: bad");
expect("searching the Plugins page", titles(Sp.pluginRows(idx, "", "weath")), ["Installed · 1", "Weather"]);
expect("each plugin opens its page", Sp.pluginRows(idx, "", "").find(r => r.title === "Weather").page, "p:weather");
const page = Sp.pluginRows(idx, "p:weather", "");
expect("a plugin's page: its actions, what it does, manage",
       titles(page), ["Weather 1.0.0 · installed · on", "Weather now", "What it does", "Shortcuts: SUPER + ALT + W",
                      "May show notifications", "Manage", "Turn off", "Update", "Remove"]);
expect("...remove asks twice", page.find(r => r.title === "Remove").confirm, true);
expect("...installed plugins can't be published (only yours)", page.some(r => r.title === "Publish to GitHub"), false);
expect("your own plugin can be published", Sp.pluginRows(idx, "p:mine", "").some(r => r.title === "Publish to GitHub"), true);
expect("browse: the curated list, installed ones marked",
       Sp.pluginRows(idx, "browse", "").slice(1).map(r => [r.title, r.tag]), [["Focus timer", ""], ["Weather", "installed"]]);
expect("...installing goes through a terminal (it shows the permissions and asks)",
       Sp.pluginRows(idx, "browse", "").find(r => r.title === "Focus timer").run.slice(-3),
       ["archelon-plugin", "install", "getarchelon/archelon-plugin-focus"]);
expect("create, nothing typed: ideas to start from", Sp.pluginRows(idx, "create", "").slice(1).every(r => r.kind === "try"), true);
expect("create, described: on to choosing the agent",
       Sp.pluginRows(idx, "create", "copy my ip").find(r => r.kind === "page").page, "build:copy my ip");
const agents = [{ cmd: "claude", name: "Claude Code" }, { cmd: "codex", name: "Codex" }];
const build = Sp.pluginRows(idx, "build:copy my ip", "", agents);
expect("build with: each installed agent",
       build.filter(r => r.kind === "action").map(r => r.title), ["Claude Code", "Codex"]);
expect("...each runs the agent on the description",
       build.filter(r => r.kind === "action").map(r => r.run), [
         ["archelon-plugin-create", "--agent", "claude", "copy my ip"],
         ["archelon-plugin-create", "--agent", "codex", "copy my ip"]]);
expect("...typing narrows the agents", Sp.pluginRows(idx, "build:copy my ip", "codex", agents).filter(r => r.kind === "action").map(r => r.title), ["Codex"]);
expect("...no agents installed: it says so", Sp.pluginRows(idx, "build:x", "", []).filter(r => r.kind !== "none" || r.title === "No agent is installed").map(r => r.title), ["Build it with", "No agent is installed", "What it builds"]);
expect("build page's name", Sp.pluginPageName(idx, "build:copy my ip"), "Build with");
expect("page names for the chips", ["create", "browse", "p:weather"].map(p => Sp.pluginPageName(idx, p)), ["Create", "Browse", "Weather"]);
expect("no index yet: still a page", titles(Sp.pluginRows(null, "", "")), ["Make and find", "Create a plugin", "Browse plugins", "Installed · 0"]);

console.log("== the Developer menu");
// What archelon-dev list --json says (tests/dev.sh checks that side).
const dev = [
  { id: "vscode", name: "Visual Studio Code", group: "Editors", summary: "Microsoft's editor", icon: "code", recommended: true, state: "missing", why: "" },
  { id: "zed", name: "Zed", group: "Editors", summary: "A fast editor", icon: "edit_note", recommended: true, state: "installed", why: "" },
  { id: "go", name: "Go", group: "Runtimes", summary: "The Go toolchain", icon: "speed", recommended: true, state: "missing", why: "" },
  { id: "commandslate", name: "CommandSlate", group: "Dev apps", summary: "Agent threads", icon: "dashboard", recommended: true,
    state: "unavailable", why: "Not available yet: archelon-commandslate isn't installed (run Update Archelon)" },
  { id: "gh", name: "GitHub CLI", group: "Dev apps", summary: "gh", icon: "commit", recommended: true, state: "installed", why: "" }
];
expect("'dev ' enters the Developer page", Sp.scopeTyped("dev "), { scope: "dev", rest: "" });
expect("'developer docker' searches it", Sp.scopeTyped("developer docker"), { scope: "dev", rest: "docker" });
expect("'devel' offers it", Sp.scopeSuggest("devel"), "dev");
expect("it's called Developer", Sp.SCOPES.dev.name, "Developer");
const devPage = Sp.devRows(dev, "");
expect("the page: install all recommended, then each group in order",
       titles(devPage), ["Recommended", "Install all recommended", "Editors · 2", "Visual Studio Code", "Zed",
                         "Runtimes · 1", "Go", "Dev apps · 2", "CommandSlate", "GitHub CLI"]);
const allRec = devPage.find(r => r.title === "Install all recommended");
expect("...install all names only what's missing (not installed, not unavailable)", allRec.subtitle, "Visual Studio Code, Go");
expect("...and runs archelon-dev install --recommended in a terminal", allRec.run.slice(-3), ["archelon-dev", "install", "--recommended"]);
expect("...in a terminal that stays open", allRec.run.slice(0, 3), ["archelon-terminal", "--title=Install recommended", "--hold"]);
const row = t => devPage.find(r => r.title === t);
expect("a missing app: Install, Enter installs it", [row("Go").tag, row("Go").hint, row("Go").kind, row("Go").run.slice(-3)],
       ["install", "↵ install", "action", ["archelon-dev", "install", "go"]]);
expect("an installed app: Installed, reinstalls only on a second Enter",
       [row("Zed").tag, row("Zed").confirm, row("Zed").run.slice(-4)], ["installed", true, ["archelon-dev", "install", "--reinstall", "zed"]]);
expect("...each confirm has its own id", new Set(devPage.filter(r => r.id).map(r => r.id)).size, devPage.filter(r => r.id).length);
expect("GitHub CLI is in the menu though Archelon preinstalls it", [row("GitHub CLI").tag, row("GitHub CLI").kind], ["installed", "action"]);
expect("CommandSlate without its script: shown, says why, does nothing",
       [row("CommandSlate").kind, row("CommandSlate").subtitle], ["none", dev[3].why]);
expect("everything installed: nothing left to install all of",
       Sp.devRows(dev.map(a => Object.assign({}, a, { state: a.state === "missing" ? "installed" : a.state })), "")
         .find(r => r.title === "Install all recommended").kind, "none");
expect("searching the page: no 'install all', only matches", titles(Sp.devRows(dev, "zed")), ["Editors · 1", "Zed"]);
expect("...by what it is too", titles(Sp.devRows(dev, "toolchain")), ["Runtimes · 1", "Go"]);
expect("...nothing matches: says so", titles(Sp.devRows(dev, "qqqq")).slice(-1), ["Nothing matches"]);
expect("before archelon-dev answers", titles(Sp.devRows(null, "")), ["Install", "Looking at what's installed…"]);
expect("no archelon-dev: says so", titles(Sp.devRows([], "")), ["Install", "The Developer menu isn't installed"]);
const devTop = [Sp.devEntry()];
expect("'developer' finds the menu in the ordinary search", Sp.rank("developer", { Archelon: devTop }).top.title, "Developer");
expect("...so does an app it installs (docker)", Sp.rank("docker", { Archelon: devTop }).top.title, "Developer");
expect("...and it opens the page", [Sp.devEntry().kind, Sp.devEntry().scope], ["scope", "dev"]);

console.log();
if (fails) { console.log(`${fails} of ${count} failed`); process.exit(1); }
console.log(`all ${count} passed`);
