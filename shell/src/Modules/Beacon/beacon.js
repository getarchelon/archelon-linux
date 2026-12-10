.pragma library
// Beacon: the thinking, with no QML in it (tests/beacon.mjs runs it in
// Node). Matching and ranking, quick answers (calculator, units, currency, colours,
// dates) and the list of Archelon actions. ArchelonBeacon.qml feeds in apps, windows,
// files and settings pages, and runs what's chosen.

// ---- matching ------------------------------------------------------------------
// Lower case, no accents, punctuation as spaces ("Theme: Ocean" matches "theme ocean").
function fold(s) {
    s = String(s || "").toLowerCase();
    try { s = s.normalize("NFD").replace(/[\u0300-\u036f]/g, ""); } catch (e) {}
    return s.replace(/[:;,!?()[\]{}"'`|\u201c\u201d\u2018\u2019\s]+/g, " ").trim();
}

// How well `query` matches `text`, 0 (not at all) to 1000. Whole text first, then a
// word that starts with it, then anywhere, then the letters in order (fuzzy).
function score(query, text) {
    const q = fold(query).trim();
    const t = fold(text);
    if (!q || !t)
        return 0;
    if (t === q)
        return 1000;
    if (t.startsWith(q))
        return 900 - Math.min(100, t.length - q.length);
    const words = t.split(/[\s\-_./:]+/);
    for (let i = 0; i < words.length; i++)
        if (words[i].startsWith(q))
            return 780 - i * 10 - Math.min(80, t.length - q.length);
    // Initials: "vsc" for "Visual Studio Code".
    const initials = words.map(w => w[0] || "").join("");
    if (q.length >= 2 && initials.startsWith(q))
        return 720;
    const at = t.indexOf(q);
    if (at >= 0)
        return 600 - Math.min(150, at * 5);
    // Fuzzy: every letter, in order; tighter is better.
    let ti = 0, first = -1, gaps = 0, last = -1;
    for (const ch of q) {
        if (ch === " ")
            continue;
        const found = t.indexOf(ch, ti);
        if (found < 0)
            return 0;
        if (first < 0)
            first = found;
        if (last >= 0)
            gaps += found - last - 1;
        last = found;
        ti = found + 1;
    }
    return Math.max(1, 400 - gaps * 12 - first * 4);
}

// The best score over a result's title and keywords (keywords count a little less).
function best(query, title, keywords) {
    let s = score(query, title);
    for (const k of keywords || [])
        s = Math.max(s, score(query, k) - 60);
    return s;
}

// ---- calculator -------------------------------------------------------------------
// A real parser (never eval): + - * / ^ % ( ), × ÷, implicit "2(3)", functions and
// constants, "20% of 150".
const FUNCS = {
    sqrt: Math.sqrt, cbrt: Math.cbrt, abs: Math.abs, round: Math.round, floor: Math.floor,
    ceil: Math.ceil, ln: Math.log, log: Math.log10, log2: Math.log2, exp: Math.exp,
    sin: x => Math.sin(x * Math.PI / 180), cos: x => Math.cos(x * Math.PI / 180),
    tan: x => Math.tan(x * Math.PI / 180), asin: x => Math.asin(x) * 180 / Math.PI,
    acos: x => Math.acos(x) * 180 / Math.PI, atan: x => Math.atan(x) * 180 / Math.PI
};
const CONSTS = { pi: Math.PI, "π": Math.PI, e: Math.E, tau: 2 * Math.PI };

function tokenize(src) {
    const out = [];
    const s = src.replace(/×/g, "*").replace(/÷/g, "/").replace(/−/g, "-").replace(/\*\*/g, "^");
    let i = 0;
    while (i < s.length) {
        const c = s[i];
        if (/\s/.test(c)) { i++; continue; }
        const num = /^(\d+(?:[.,]\d+)?|\.\d+)(?:e[+-]?\d+)?/i.exec(s.slice(i));
        if (num) {
            out.push({ t: "num", v: parseFloat(num[0].replace(",", ".")) });
            i += num[0].length;
            continue;
        }
        const word = /^[a-zπ]+\d?/i.exec(s.slice(i));
        if (word) {
            const w = word[0].toLowerCase();
            if (w in FUNCS) out.push({ t: "fn", v: w });
            else if (w in CONSTS) out.push({ t: "num", v: CONSTS[w] });
            else if (w === "of") out.push({ t: "op", v: "of" });
            else return null;   // a word we don't know: not a sum
            i += word[0].length;
            continue;
        }
        if ("+-*/^%()".includes(c)) {
            out.push({ t: c === "(" || c === ")" ? c : "op", v: c });
            i++;
            continue;
        }
        return null;
    }
    return out;
}

function calc(src) {
    const text = String(src || "").trim().replace(/=\s*$/, "");
    if (!/[\d.πe]/i.test(text))
        return null;
    const toks = tokenize(text);
    if (!toks || toks.length === 0)
        return null;
    // Something to work out: an operator, a function or a constant (not just "42").
    if (!toks.some(t => t.t === "op" || t.t === "fn" || t.t === "(") && !/^(pi|π|e|tau)$/i.test(text))
        return null;
    let pos = 0;
    const peek = () => toks[pos];
    const take = () => toks[pos++];

    function primary() {
        const t = take();
        if (!t) throw new Error("end");
        if (t.t === "num") return t.v;
        if (t.t === "op" && t.v === "-") return -factor();
        if (t.t === "op" && t.v === "+") return factor();
        if (t.t === "(") {
            const v = expr();
            if (peek() && peek().t === ")") take();
            return v;
        }
        if (t.t === "fn") {
            const f = FUNCS[t.v];
            const arg = factor();
            return f(arg);
        }
        throw new Error("unexpected");
    }
    // A number then "%": a percentage (or "20% of 150").
    function postfix() {
        let v = primary();
        while (peek() && peek().t === "op" && peek().v === "%") {
            take();
            if (peek() && peek().t === "op" && peek().v === "of") {
                take();
                return v / 100 * factor();
            }
            v = v / 100;
        }
        return v;
    }
    function factor() {
        const base = postfix();
        if (peek() && peek().t === "op" && peek().v === "^") {
            take();
            return Math.pow(base, factor());   // right-associative
        }
        return base;
    }
    function term() {
        let v = factor();
        for (;;) {
            const t = peek();
            if (t && t.t === "op" && (t.v === "*" || t.v === "/")) {
                take();
                const r = factor();
                v = t.v === "*" ? v * r : v / r;
            } else if (t && (t.t === "(" || t.t === "fn" || t.t === "num")) {
                v = v * factor();   // implicit: 2(3), 2pi
            } else {
                return v;
            }
        }
    }
    function expr() {
        let v = term();
        for (;;) {
            const t = peek();
            if (t && t.t === "op" && (t.v === "+" || t.v === "-")) {
                take();
                const r = term();
                v = t.v === "+" ? v + r : v - r;
            } else {
                return v;
            }
        }
    }
    try {
        const v = expr();
        if (pos !== toks.length || !isFinite(v))
            return null;
        return { value: v, text: formatNumber(v) };
    } catch (e) {
        return null;
    }
}

// 1234567.891 -> "1,234,567.891" (own formatting: Qt's toLocaleString ignores options).
function group(intPart) {
    return intPart.replace(/\B(?=(\d{3})+(?!\d))/g, ",");
}
function fixed(v, places) {
    const [i, f] = Math.abs(v).toFixed(places).split(".");
    return (v < 0 ? "-" : "") + group(i) + (f ? "." + f : "");
}
function formatNumber(v) {
    const a = Math.abs(v);
    if (a !== 0 && (a < 1e-6 || a >= 1e15))
        return v.toExponential(6).replace(/\.?0+e/, "e");
    const [i, f] = String(parseFloat(a.toPrecision(12))).split(".");
    return (v < 0 ? "-" : "") + group(i) + (f ? "." + f : "");
}

// ---- units ------------------------------------------------------------------------
// Each unit: [category, factor to the base unit]. Temperature is special.
const UNITS = (function () {
    const u = {};
    const add = (cat, factor, ...names) => names.forEach(n => u[n] = [cat, factor]);
    add("length", 0.001, "mm", "millimetre", "millimetres", "millimeter", "millimeters");
    add("length", 0.01, "cm", "centimetre", "centimetres", "centimeter", "centimeters");
    add("length", 1, "m", "metre", "metres", "meter", "meters");
    add("length", 1000, "km", "kilometre", "kilometres", "kilometer", "kilometers");
    add("length", 0.0254, "in", "inch", "inches", "\"");
    add("length", 0.3048, "ft", "foot", "feet", "'");
    add("length", 0.9144, "yd", "yard", "yards");
    add("length", 1609.344, "mi", "mile", "miles");
    add("length", 1852, "nmi", "nautical mile", "nautical miles");
    add("mass", 0.001, "mg", "milligram", "milligrams");
    add("mass", 1, "g", "gram", "grams");
    add("mass", 1000, "kg", "kilo", "kilos", "kilogram", "kilograms");
    add("mass", 1e6, "t", "tonne", "tonnes");
    add("mass", 28.349523125, "oz", "ounce", "ounces");
    add("mass", 453.59237, "lb", "lbs", "pound", "pounds");
    add("mass", 6350.29318, "st", "stone", "stones");
    add("volume", 0.001, "ml", "millilitre", "millilitres", "milliliter", "milliliters");
    add("volume", 1, "l", "litre", "litres", "liter", "liters");
    add("volume", 3.785411784, "gal", "gallon", "gallons");
    add("volume", 4.54609, "ukgal", "imperial gallon", "imperial gallons");
    add("volume", 0.946352946, "qt", "quart", "quarts");
    add("volume", 0.473176473, "pt", "pint", "pints");
    add("volume", 0.56826125, "ukpt", "imperial pint", "imperial pints");
    add("volume", 0.24, "cup", "cups");
    add("volume", 0.0295735296, "floz", "fl oz", "fluid ounce", "fluid ounces");
    add("volume", 0.00492892159, "tsp", "teaspoon", "teaspoons");
    add("volume", 0.0147867648, "tbsp", "tablespoon", "tablespoons");
    add("data", 1, "b", "byte", "bytes");
    add("data", 1000, "kb", "kilobyte", "kilobytes");
    add("data", 1e6, "mb", "megabyte", "megabytes");
    add("data", 1e9, "gb", "gigabyte", "gigabytes");
    add("data", 1e12, "tb", "terabyte", "terabytes");
    add("data", 1024, "kib");
    add("data", 1048576, "mib");
    add("data", 1073741824, "gib");
    add("data", 1099511627776, "tib");
    add("time", 0.001, "ms", "millisecond", "milliseconds");
    add("time", 1, "s", "sec", "secs", "second", "seconds");
    add("time", 60, "min", "mins", "minute", "minutes");
    add("time", 3600, "h", "hr", "hrs", "hour", "hours");
    add("time", 86400, "d", "day", "days");
    add("time", 604800, "wk", "week", "weeks");
    add("time", 31557600, "yr", "year", "years");
    add("speed", 1, "m/s", "mps");
    add("speed", 1 / 3.6, "km/h", "kmh", "kph");
    add("speed", 0.44704, "mph");
    add("speed", 0.514444, "knot", "knots", "kn");
    add("area", 1, "m2", "m²", "square metre", "square metres", "sqm");
    add("area", 1e6, "km2", "km²", "square kilometre", "square kilometres");
    add("area", 10000, "ha", "hectare", "hectares");
    add("area", 4046.8564224, "acre", "acres");
    add("area", 0.09290304, "ft2", "ft²", "sq ft", "square foot", "square feet");
    ["c", "°c", "celsius", "f", "°f", "fahrenheit", "k", "kelvin"].forEach(n => u[n] = ["temperature", 0]);
    return u;
})();
const UNIT_NAMES = Object.keys(UNITS).sort((a, b) => b.length - a.length);
const SHORT = { celsius: "°C", "°c": "°C", c: "°C", fahrenheit: "°F", "°f": "°F", f: "°F", kelvin: "K", k: "K" };

function toKelvin(v, u) {
    const n = SHORT[u];
    return n === "°C" ? v + 273.15 : n === "°F" ? (v - 32) * 5 / 9 + 273.15 : v;
}
function fromKelvin(v, u) {
    const n = SHORT[u];
    return n === "°C" ? v - 273.15 : n === "°F" ? (v - 273.15) * 9 / 5 + 32 : v;
}

function unitIn(s) {
    s = s.trim().toLowerCase();
    return UNITS[s] ? s : null;
}

// "5 km in mi", "100 f to c", "3.5 gb as mib", "10 kg lb"
function convert(src) {
    const m = /^\s*(-?\d+(?:[.,]\d+)?)\s*(.+?)\s+(?:in|to|as|into|=|->|→)?\s*([a-z°²"'/ ]+?)\s*$/i.exec(String(src || ""));
    if (!m)
        return null;
    const v = parseFloat(m[1].replace(",", "."));
    const from = unitIn(m[2]);
    const to = unitIn(m[3]);
    if (!from || !to || from === to)
        return null;
    const [cf, ff] = UNITS[from];
    const [ct, ft] = UNITS[to];
    if (cf !== ct)
        return null;
    const out = cf === "temperature" ? fromKelvin(toKelvin(v, from), to) : v * ff / ft;
    const label = u => SHORT[u] || u;
    return { value: out, text: formatNumber(out) + " " + label(to), detail: formatNumber(v) + " " + label(from) };
}

// ---- currency ------------------------------------------------------------------
const SYMBOLS = { "$": "USD", "€": "EUR", "£": "GBP", "¥": "JPY", "₹": "INR", "₩": "KRW", "₽": "RUB", "₺": "TRY", "₿": "BTC" };
const CURRENCY_WORDS = { dollar: "USD", dollars: "USD", euro: "EUR", euros: "EUR", pound: "GBP", pounds: "GBP",
                         quid: "GBP", yen: "JPY", rupee: "INR", rupees: "INR", franc: "CHF", francs: "CHF" };

function currencyCode(s, rates) {
    s = s.trim();
    const w = CURRENCY_WORDS[s.toLowerCase()] || SYMBOLS[s] || s.toUpperCase();
    return w === rates.base || (rates.rates && w in rates.rates) ? w : null;
}

// "20 usd in eur", "£50 to $", "100 euros in yen". rates: {base: "EUR", rates: {USD: 1.08, ...}, date}
function currency(src, rates) {
    if (!rates || !rates.rates)
        return null;
    let s = String(src || "").trim();
    // A leading symbol: "£50 in usd" -> "50 £ in usd"
    const sym = /^([$€£¥₹₩₽₺₿])\s*(\d)/.exec(s);
    if (sym)
        s = s.slice(1).replace(/^(\s*-?\d+(?:[.,]\d+)?)/, "$1 " + sym[1]);
    const m = /^\s*(-?\d+(?:[.,]\d+)?)\s*([a-z$€£¥₹₩₽₺₿]+)\s+(?:in|to|as|into|=|->|→)?\s*([a-z$€£¥₹₩₽₺₿]+)\s*$/i.exec(s);
    if (!m)
        return null;
    const v = parseFloat(m[1].replace(",", "."));
    const from = currencyCode(m[2], rates);
    const to = currencyCode(m[3], rates);
    if (!from || !to || from === to)
        return null;
    const rate = c => c === rates.base ? 1 : rates.rates[c];
    const out = v / rate(from) * rate(to);
    const money = (x, c) => fixed(x, 2) + " " + c;
    return { value: out, text: money(out, to), detail: money(v, from) + (rates.date ? " · rates of " + rates.date : "") };
}

// ---- colours --------------------------------------------------------------------
function clamp(x, lo, hi) { return Math.max(lo, Math.min(hi, x)); }
function hex2(n) { return clamp(Math.round(n), 0, 255).toString(16).padStart(2, "0"); }

function rgbToHsl(r, g, b) {
    r /= 255; g /= 255; b /= 255;
    const mx = Math.max(r, g, b), mn = Math.min(r, g, b);
    let h = 0, s = 0;
    const l = (mx + mn) / 2;
    if (mx !== mn) {
        const d = mx - mn;
        s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn);
        h = mx === r ? (g - b) / d + (g < b ? 6 : 0) : mx === g ? (b - r) / d + 2 : (r - g) / d + 4;
        h *= 60;
    }
    return [Math.round(h), Math.round(s * 100), Math.round(l * 100)];
}

function hslToRgb(h, s, l) {
    s /= 100; l /= 100;
    const k = n => (n + h / 30) % 12;
    const a = s * Math.min(l, 1 - l);
    const f = n => l - a * Math.max(-1, Math.min(k(n) - 3, Math.min(9 - k(n), 1)));
    return [f(0) * 255, f(8) * 255, f(4) * 255];
}

// "#e11d48", "e11d48" isn't (too easily a word), "#fff", "rgb(225, 29, 72)", "hsl(347 77% 50%)"
function colour(src) {
    const s = String(src || "").trim().toLowerCase();
    let r, g, b, m;
    if ((m = /^#([0-9a-f]{3}|[0-9a-f]{6})$/.exec(s))) {
        let h = m[1];
        if (h.length === 3) h = h.split("").map(c => c + c).join("");
        r = parseInt(h.slice(0, 2), 16); g = parseInt(h.slice(2, 4), 16); b = parseInt(h.slice(4, 6), 16);
    } else if ((m = /^rgba?\(\s*(\d+)[\s,]+(\d+)[\s,]+(\d+)/.exec(s))) {
        r = +m[1]; g = +m[2]; b = +m[3];
        if (r > 255 || g > 255 || b > 255) return null;
    } else if ((m = /^hsla?\(\s*(\d+)[\s,]+(\d+)%?[\s,]+(\d+)%?/.exec(s))) {
        [r, g, b] = hslToRgb(+m[1], +m[2], +m[3]);
    } else {
        return null;
    }
    const hex = "#" + hex2(r) + hex2(g) + hex2(b);
    const [h, sl, l] = rgbToHsl(r, g, b);
    return { hex: hex, text: hex, detail: `rgb(${Math.round(r)}, ${Math.round(g)}, ${Math.round(b)}) · hsl(${h} ${sl}% ${l}%)` };
}

// ---- dates ------------------------------------------------------------------------
const MONTHS = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"];
const NAMED = { christmas: [11, 25], xmas: [11, 25], "new year": [0, 1], "new years": [0, 1], halloween: [9, 31],
                "valentines": [1, 14], "valentine's day": [1, 14] };

// A date in the future (this year's, or next year's if it has passed), or a full date.
function parseDate(s, now) {
    s = s.trim().toLowerCase().replace(/(\d)(st|nd|rd|th)\b/, "$1");
    let m;
    if ((m = /^(\d{4})-(\d{1,2})-(\d{1,2})$/.exec(s)))
        return new Date(+m[1], +m[2] - 1, +m[3]);
    let month = -1, day = -1;
    if (NAMED[s]) {
        [month, day] = NAMED[s];
    } else if ((m = /^(\d{1,2})\s+([a-z]+)$/.exec(s))) {
        day = +m[1]; month = MONTHS.indexOf(m[2].slice(0, 3));
    } else if ((m = /^([a-z]+)\s+(\d{1,2})$/.exec(s))) {
        day = +m[2]; month = MONTHS.indexOf(m[1].slice(0, 3));
    } else if ((m = /^(\d{1,2})\/(\d{1,2})(?:\/(\d{2,4}))?$/.exec(s))) {
        day = +m[1]; month = +m[2] - 1;   // day/month, as in the UK
        if (m[3]) return new Date(m[3].length === 2 ? 2000 + +m[3] : +m[3], month, day);
    } else {
        return null;
    }
    if (month < 0 || month > 11 || day < 1 || day > 31)
        return null;
    const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    let d = new Date(now.getFullYear(), month, day);
    if (d < today)
        d = new Date(now.getFullYear() + 1, month, day);
    return d;
}

// "days until 25 dec", "how long until christmas", "days since 2026-01-01"
function dates(src, now) {
    now = now || new Date();
    const s = String(src || "").trim().toLowerCase();
    const m = /^(?:how (?:long|many days) |days? )?(until|till|to|since)\s+(.+)$/.exec(s);
    if (!m)
        return null;
    const since = m[1] === "since";
    let d = parseDate(m[2], now);
    if (!d)
        return null;
    const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    if (since && d > today) d = new Date(d.getFullYear() - 1, d.getMonth(), d.getDate());
    const days = Math.round((since ? today - d : d - today) / 86400000);
    const DAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
    const when = DAYS[d.getDay()] + " " + d.getDate() + " " + MONTHS[d.getMonth()][0].toUpperCase()
                 + MONTHS[d.getMonth()].slice(1) + " " + d.getFullYear();
    const word = days === 1 ? "day" : "days";
    return { value: days, text: days + " " + word, detail: (since ? "since " : "until ") + when };
}

// ---- answers: the first that understands the query ------------------------------------
function answer(query, rates, now) {
    return (function () {
        const c = currency(query, rates);
        if (c) return Object.assign({ kind: "currency", icon: "currency_exchange" }, c);
        const u = convert(query);
        if (u) return Object.assign({ kind: "convert", icon: "straighten" }, u);
        const col = colour(query);
        if (col) return Object.assign({ kind: "colour", icon: "palette" }, col);
        const d = dates(query, now);
        if (d) return Object.assign({ kind: "date", icon: "event" }, d);
        const k = calc(query);
        if (k) return Object.assign({ kind: "calc", icon: "calculate", detail: String(query).trim() }, k);
        return null;
    })();
}

// ---- Archelon actions ----------------------------------------------------------------
// run: a command (argv); hypr: Lua for `hyprctl eval`. Keywords help the search.
function sh(cmd) { return ["sh", "-c", cmd]; }

function actions() {
    const a = [
        { id: "home", title: "Beam me home", subtitle: "The desktop · Super + D", icon: "home",
          keywords: ["desktop", "home", "show desktop"], hypr: "require(\"user.workspaces\").toggle_desktop()" },
        { id: "update", title: "Update Archelon", subtitle: "Archelon, its fixes and every package, in a terminal", icon: "system_update_alt",
          keywords: ["update", "upgrade", "pacman", "archelon-update"],
          run: ["archelon-terminal", "--title=Update Archelon", "--hold", "--", "/usr/local/bin/archelon-update"] },
        { id: "clipboard", title: "Clipboard history", subtitle: "Super + V", icon: "content_paste",
          keywords: ["clipboard", "paste", "copied"], run: ["archelon-shell", "ipc", "call", "clipboard", "toggle"] },
        { id: "notifications", title: "Notifications", subtitle: "Super + N", icon: "notifications",
          keywords: ["notifications", "alerts"], run: ["archelon-shell", "ipc", "call", "notifications", "toggle"] },
        { id: "settings", title: "Settings", subtitle: "Super + ,", icon: "settings",
          keywords: ["settings", "preferences", "options", "control panel"], run: ["archelon-shell", "ipc", "call", "settings", "focusOrToggle"] }
    ];
    // Themes, screenshots and recording, power: built-in plugins now
    // (plugins/ in the repo), in Beacon through archelon-plugin's index.
    return a;
}

// ---- putting it together ------------------------------------------------------------
// groups: {name: [{title, subtitle, keywords, minScore, boost, ...}]}. Returns the top hit and the groups,
// each sorted and cut to `per` (a number, or {group: number}), in order of their best result.
const ORDER = ["Apps", "Windows", "Archelon", "Settings", "Files"];
const MIN_MATCH = 220;   // below this, a fuzzy match is noise

function rank(query, groups, per) {
    const limit = name => (typeof per === "object" && per !== null ? per[name] : per) || 5;
    const out = [];
    let top = null;
    for (const name of ORDER) {
        const items = (groups[name] || [])
            // minScore: already matched elsewhere (an app by its keywords, a setting by its
            // description), so it stays even when the title doesn't match.
            .map(it => {
                // Loose fuzzy hits (letters scattered through a long name) don't count;
                // a boost only lifts things that matched.
                const m = best(query, it.title, it.keywords);
                const base = Math.max(m >= MIN_MATCH ? m : 0, it.minScore || 0);
                return Object.assign({}, it, { group: name, score: base > 0 ? base + (it.boost || 0) : 0 });
            })
            .filter(it => it.score > 0)
            .sort((a, b) => b.score - a.score);
        if (items.length === 0)
            continue;
        out.push({ name: name, items: items.slice(0, limit(name)), best: items[0].score });
        if (!top || items[0].score > top.score)
            top = items[0];
    }
    out.sort((a, b) => b.best - a.best);
    return { top: top, groups: out };
}

// ---- browsing: scopes (tags) and apps grouped by use ------------------------------

// What an app is for, from its .desktop Categories. The first group that matches wins,
// so the order matters (Steam is Games, not Web; a terminal is System, not
// Utilities; Evince is Documents).
var CATEGORIES = [
    { key: "archelon", name: "Archelon", icon: "bolt", match: ["X-Archelon"] },
    { key: "games", name: "Games", icon: "sports_esports", match: ["Game", "Emulator"] },
    { key: "dev", name: "Code & development", icon: "code", match: ["Development", "IDE", "TextEditor", "Building", "Debugger", "RevisionControl"] },
    { key: "web", name: "Web & chat", icon: "public", match: ["WebBrowser", "Email", "Chat", "InstantMessaging", "IRCClient", "Network"] },
    { key: "media", name: "Music & video", icon: "play_circle", match: ["AudioVideo", "Audio", "Video", "Player", "Music", "Recorder", "Midi"] },
    { key: "office", name: "Documents & office", icon: "description", match: ["Office", "WordProcessor", "Spreadsheet", "Presentation", "Viewer"] },
    { key: "graphics", name: "Photos & graphics", icon: "palette", match: ["Graphics", "Photography", "2DGraphics", "3DGraphics", "RasterGraphics", "VectorGraphics", "Scanning"] },
    { key: "learn", name: "Learning & science", icon: "school", match: ["Education", "Science", "Math", "Astronomy"] },
    { key: "settings", name: "Settings", icon: "tune", match: ["Settings", "DesktopSettings", "HardwareSettings"] },
    { key: "system", name: "System", icon: "memory", match: ["System", "TerminalEmulator", "FileManager", "Monitor", "PackageManager", "Security"] },
    { key: "tools", name: "Utilities", icon: "handyman", match: ["Utility", "Accessories", "Calculator", "Archiving", "Compression", "Clock", "TextTools"] }
];
var OTHER = { key: "other", name: "Other", icon: "apps", match: [] };
// How the groups are listed (an everyday order), whatever order they match in.
var SHOW_ORDER = ["archelon", "web", "dev", "office", "graphics", "media", "games", "learn", "tools", "system", "settings", "other"];

// An app's categories, plus X-Archelon for Archelon's own entries (Theme,
// Update, Screenshot, Screen Recording...).
function appCategories(a) {
    const cats = (a.categories || []).slice();
    const id = (a.id || "").toLowerCase();
    if (/^archelon/.test(id) || (a.icon || "").indexOf("archelon") === 0)
        cats.push("X-Archelon");
    return cats;
}

function categoryOf(categories) {
    const cats = categories || [];
    for (const c of CATEGORIES)
        if (c.match.some(m => cats.indexOf(m) >= 0))
            return c;
    return OTHER;
}
function categoryByKey(key) {
    return CATEGORIES.find(c => c.key === key) || (key === OTHER.key ? OTHER : null);
}

// Apps grouped by use: [{cat, apps}] in SHOW_ORDER (Other last), each A-Z.
// apps: [{name, categories, ...}]
function groupApps(apps) {
    const by = {};
    for (const a of apps) {
        const c = categoryOf(appCategories(a));
        (by[c.key] = by[c.key] || []).push(a);
    }
    const out = [];
    for (const key of SHOW_ORDER) {
        const c = categoryByKey(key);
        if (by[key])
            out.push({ cat: c, apps: by[key].sort((x, y) => fold(x.name).localeCompare(fold(y.name))) });
    }
    return out;
}

// Scopes narrow the search to one kind of thing; typed as a word and a space
// ("apps ", "settings wifi") or chosen from a "Browse" row.
var SCOPES = {
    apps: { key: "apps", name: "Apps", icon: "apps", hint: "Search apps, or pick a kind" },
    files: { key: "files", name: "Files", icon: "folder", hint: "Search files and folders" },
    settings: { key: "settings", name: "Settings", icon: "settings", hint: "Search settings" },
    windows: { key: "windows", name: "Windows", icon: "select_window", hint: "Search open windows" },
    plugins: { key: "plugins", name: "Plugins", icon: "extension", hint: "Search your plugins, or make one" },
    dev: { key: "dev", name: "Developer", icon: "code", hint: "Search developer apps to install" }
};
var SCOPE_WORDS = {
    apps: "apps", app: "apps", applications: "apps", programs: "apps", installed: "apps",
    files: "files", file: "files", folders: "files", documents: "files",
    settings: "settings", setting: "settings", preferences: "settings",
    windows: "windows", window: "windows", open: "windows",
    plugins: "plugins", plugin: "plugins", extensions: "plugins", addons: "plugins",
    dev: "dev", developer: "dev"
};

// "apps " / "apps:" / "settings wifi" at the start: {scope, rest}; else null.
function scopeTyped(text) {
    const m = /^\s*([A-Za-z]+)(?::\s*|\s+)([\s\S]*)$/.exec(text || "");
    if (!m)
        return null;
    const s = SCOPE_WORDS[m[1].toLowerCase()];
    return s ? { scope: s, rest: m[2] } : null;
}

// A scope worth offering for what's typed so far ("app", "instal", "sett"), or "".
function scopeSuggest(text) {
    const q = (text || "").trim().toLowerCase();
    if (q.length < 3 || q.indexOf(" ") >= 0)
        return "";
    for (const w in SCOPE_WORDS)
        if (w.length >= q.length && w.indexOf(q) === 0 && w !== "open")
            return SCOPE_WORDS[w];
    return "";
}

// ---- the Developer menu (archelon-dev list --json) ------------------------------------
// [{id, name, group, summary, icon, recommended, state: installed|missing|unavailable, why}]
// Installing runs archelon-dev in a terminal, so you see it work (and type your password).
function devInstall(title, args) {
    return pluginTerminal(title, ["archelon-dev", "install"].concat(args));
}

// The way in from the ordinary search: "Developer" (and the apps it offers, by name).
function devEntry() {
    return { id: "developer", title: "Developer", subtitle: "Install editors, runtimes, Docker and dev apps in one click",
             icon: "code", tag: "menu", hint: "↵ ›", kind: "scope", scope: "dev", boost: 60,
             keywords: ["developer", "development", "programming", "install", "sdk", "toolchain", "ide",
                        "vs code", "visual studio code", "zed", "jetbrains", "node", "python", "go", "golang",
                        "rust", "dotnet", ".net", "docker", "bruno", "dbeaver", "glab", "gitlab", "gh", "github cli",
                        "commandslate"] };
}

// The page: "Install all recommended", then each app under its group. list: null while
// archelon-dev hasn't answered yet.
function devRows(list, q) {
    const out = [];
    if (list === null || list === undefined) {
        out.push({ type: "header", title: "Install" });
        out.push({ type: "item", title: "Looking at what's installed…", icon: "hourglass_empty", tag: "", hint: "", kind: "none", subtitle: "" });
        return out;
    }
    if (!list.length) {
        out.push({ type: "header", title: "Install" });
        out.push({ type: "item", title: "The Developer menu isn't installed", icon: "error", tag: "", hint: "", kind: "none",
                   subtitle: "Update Archelon to get archelon-dev" });
        return out;
    }
    if (!q) {
        const todo = list.filter(a => a.recommended && a.state === "missing");
        out.push({ type: "header", title: "Recommended" });
        out.push(todo.length
            ? { type: "item", title: "Install all recommended", icon: "download_for_offline", tag: String(todo.length),
                subtitle: todo.map(a => a.name).join(", "), hint: "↵ install", kind: "action", id: "dev-recommended",
                run: devInstall("Install recommended", ["--recommended"]) }
            : { type: "item", title: "Install all recommended", icon: "check_circle", tag: "", hint: "", kind: "none",
                subtitle: "Everything recommended is installed" });
    }
    const shown = list.filter(a => !q || best(q, a.name, [a.summary || "", a.id, a.group || ""]) > 0);
    const groups = [];
    for (const a of shown)
        if (groups.indexOf(a.group) < 0)
            groups.push(a.group);
    for (const g of groups) {
        const apps = shown.filter(a => a.group === g);
        out.push({ type: "header", title: g + " · " + apps.length });
        for (const a of apps) {
            const row = { type: "item", title: a.name, subtitle: a.summary || "", icon: a.icon || "download",
                          id: "dev-" + a.id, devId: a.id };
            if (a.state === "installed")
                Object.assign(row, { tag: "installed", hint: "↵ twice: reinstall", kind: "action", confirm: true,
                                     confirmText: "Installed · press ↵ again to reinstall",
                                     run: devInstall("Reinstall " + a.name, ["--reinstall", a.id]) });
            else if (a.state === "unavailable")
                Object.assign(row, { tag: "not yet", hint: "", kind: "none", subtitle: a.why || "Not available yet" });
            else
                Object.assign(row, { tag: "install", hint: "↵ install", kind: "action",
                                     run: devInstall("Install " + a.name, [a.id]) });
            out.push(row);
        }
    }
    if (!shown.length)
        out.push({ type: "item", title: "Nothing matches", icon: "search_off", tag: "", hint: "", kind: "none",
                   subtitle: "archelon-dev list shows everything it installs" });
    return out;
}

// ---- plugins (archelon-plugin's index.json: {entries, plugins, catalog}) ---------------
// The Plugins scope's pages: "" (make one, browse, yours), "create", "browse", "p:<id>".
// Rows are plain data: kind "page" goes to a page, "action" runs `run` (twice for
// confirm), "try" fills the search box.
function pluginTerminal(title, argv) {
    return ["archelon-terminal", "--title=" + title, "--hold", "--"].concat(argv);
}

// Plugin entries for the ordinary search (they join "Archelon").
function pluginActions(index) {
    return ((index && index.entries) || []).map(e => ({
        id: e.id, title: e.title, subtitle: e.subtitle, icon: e.icon || "extension",
        keywords: e.keywords || [], run: e.run, confirm: !!e.confirm
    }));
}

function pluginPageName(index, page) {
    if (page === "create") return "Create";
    if (page.indexOf("build:") === 0) return "Build with";
    if (page === "browse") return "Browse";
    if (page.indexOf("p:") === 0) {
        const p = ((index && index.plugins) || []).find(x => x.id === page.slice(2));
        return p ? (p.name || p.id) : page.slice(2);
    }
    return "";
}

var PLUGIN_IDEAS = [
    "A shortcut that opens my GitHub notifications",
    "Show today's weather when I log in",
    "A Beacon entry that starts a 25-minute focus timer",
    "Copy my public IP address"
];

function pluginRows(index, page, q, agents) {
    const plugins = (index && index.plugins) || [];
    const catalog = (index && index.catalog) || [];
    const out = [];
    const match = (title, words) => !q || best(q, title, words || []) > 0;
    if (page === "create") {
        out.push({ type: "header", title: q ? "Build it with an agent" : "Describe the plugin you want" });
        if (q) {
            out.push({ type: "item", title: "Build: “" + q + "”", icon: "auto_awesome", tag: "agent", hint: "↵ choose ›",
                       subtitle: "Choose which agent builds it; it asks you what to call it first",
                       kind: "page", page: "build:" + q });
            out.push({ type: "item", title: "Start from a blank plugin", icon: "note_add", tag: "", hint: "↵ make",
                       subtitle: "A ready-to-edit plugin in ~/.config/archelon/plugins, opened in a terminal",
                       kind: "action", run: pluginTerminal("New plugin", ["archelon-plugin-create", "--blank", q]) });
        } else {
            for (const idea of PLUGIN_IDEAS)
                out.push({ type: "try", title: idea, icon: "lightbulb", tag: "", hint: "↵ use this", kind: "try" });
        }
        return out;
    }
    // Build it with: the description is in the page name ("build:<what you want>");
    // each installed agent can take it from there, in a terminal.
    if (page.indexOf("build:") === 0) {
        const want = page.slice(6);
        const choices = agents || [];
        out.push({ type: "header", title: "Build it with" });
        for (const a of choices.filter(a => match(a.name, [a.cmd])))
            out.push({ type: "item", title: a.name, icon: "smart_toy", tag: a.cmd,
                       hint: "↵ build", subtitle: "Asks what to call it, builds it, tests it, asks before publishing",
                       kind: "action", run: ["archelon-plugin-create", "--agent", a.cmd, want] });
        if (!choices.length)
            out.push({ type: "item", title: "No agent is installed", icon: "smart_toy", tag: "", hint: "", kind: "none",
                       subtitle: "Install Claude Code, Codex or another, or go back and start from a blank plugin" });
        out.push({ type: "header", title: "What it builds" });
        out.push({ type: "item", title: want, icon: "description", tag: "", hint: "", kind: "none", subtitle: "Nothing is made until you've named it" });
        return out;
    }
    if (page === "browse") {
        const list = catalog.filter(c => match(c.name, [c.description, c.id]));
        out.push({ type: "header", title: "Plugins to install · " + list.length });
        for (const c of list)
            out.push({ type: "item", title: c.name, subtitle: c.description, icon: c.installed ? "check_circle" : "download",
                       tag: c.installed ? "installed" : "", hint: c.installed ? "↵ open" : "↵ install",
                       kind: c.installed ? "page" : "action", page: "p:" + c.id,
                       run: pluginTerminal("Install " + c.name, ["archelon-plugin", "install", c.source]) });
        if (!list.length)
            out.push({ type: "item", title: q ? "Nothing matches" : "The list is empty", icon: "search_off", tag: "",
                       hint: "", kind: "none", subtitle: "Anyone's plugin installs from its link: archelon-plugin install <url>" });
        return out;
    }
    if (page.indexOf("p:") === 0) {
        const p = plugins.find(x => x.id === page.slice(2));
        if (!p) return [{ type: "header", title: "Not installed" }];
        if (p.error) {
            out.push({ type: "header", title: "Broken" });
            out.push({ type: "item", title: p.error, icon: "error", tag: "", hint: "", kind: "none", subtitle: "" });
            return out;
        }
        const state = p.enabled ? "on" : (p.why || "off");
        out.push({ type: "header", title: p.name + " " + p.version + " · " + p.kind + " · " + state });
        for (const a of (p.actions || []).filter(a => match(a.title)))
            out.push({ type: "item", title: a.title, subtitle: p.name, icon: a.icon, tag: "action", hint: p.enabled ? "↵ run" : "",
                       kind: p.enabled ? "action" : "none", run: a.run, confirm: a.confirm, id: "pa-" + p.id + "-" + a.title });
        const more = [];
        if (p.shortcuts && p.shortcuts.length) more.push("Shortcuts: " + p.shortcuts.join(", "));
        if (p.hooks && p.hooks.length) more.push("Runs on: " + p.hooks.join(", "));
        if (p.permissions && p.permissions.length) more.push("May " + p.permissions.join(", "));
        if (more.length) {
            out.push({ type: "header", title: "What it does" });
            for (const m of more)
                out.push({ type: "item", title: m, icon: "info", tag: "", hint: "", kind: "none", subtitle: "" });
        }
        out.push({ type: "header", title: "Manage" });
        out.push(p.disabled
            ? { type: "item", title: "Turn on", icon: "toggle_off", tag: "", hint: "↵", kind: "action", subtitle: p.name,
                run: ["archelon-plugin", "enable", p.id] }
            : { type: "item", title: "Turn off", icon: "toggle_on", tag: "", hint: "↵", kind: "action", subtitle: p.name,
                run: ["archelon-plugin", "disable", p.id] });
        if (p.kind === "installed")
            out.push({ type: "item", title: "Update", icon: "update", tag: "", hint: "↵", kind: "action",
                       subtitle: p.source || "from where it came", run: pluginTerminal("Update " + p.name, ["archelon-plugin", "update", p.id]) });
        if (p.kind === "yours")
            out.push({ type: "item", title: "Publish to GitHub", icon: "publish", tag: "", hint: "↵", kind: "action",
                       subtitle: "A public repository, tagged archelon-plugin; it asks first",
                       run: pluginTerminal("Publish " + p.name, ["archelon-plugin", "publish", p.id]) });
        if (p.kind !== "built-in")
            out.push({ type: "item", title: "Remove", icon: "delete", tag: "", hint: "↵ twice", kind: "action", confirm: true,
                       id: "remove-" + p.id, subtitle: p.name, run: ["archelon-plugin", "remove", "--yes", p.id] });
        return out;
    }
    // The Plugins page itself.
    if (!q) {
        out.push({ type: "header", title: "Make and find" });
        out.push({ type: "item", title: "Create a plugin", subtitle: "Say what you want; an agent builds it", icon: "auto_awesome",
                   tag: "", hint: "↵ ›", kind: "page", page: "create" });
        out.push({ type: "item", title: "Browse plugins", subtitle: catalog.length + " to install", icon: "storefront",
                   tag: "", hint: "↵ ›", kind: "page", page: "browse" });
    }
    const mine = plugins.filter(p => match(p.name || p.id, [p.description || "", p.id]));
    out.push({ type: "header", title: "Installed · " + mine.length });
    for (const p of mine)
        out.push({ type: "item", title: p.name || p.id, subtitle: p.error || (p.enabled ? p.description : (p.why || "off")),
                   icon: p.error ? "error" : (p.enabled ? "extension" : "extension_off"), tag: p.kind, hint: "↵ ›",
                   kind: "page", page: "p:" + p.id });
    return out;
}
