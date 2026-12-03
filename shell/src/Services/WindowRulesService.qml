pragma Singleton
pragma ComponentBehavior: Bound

// The shell's Hyprland window rules (~/.config/hypr/dms/windowrules.lua): read, add, update,
// remove and reorder them (callers reload Hyprland after: CompositorService.reloadAfterWindowRuleWrite). The file format is in
// Common/HyprWindowRules.js. Operations run one at a time (each rewrites the whole file).
//   list(cb)                 cb(error, rules)
//   add(rule, cb) / update(id, rule, cb) / remove(id, cb) / reorder(ids, cb)   cb(error)

import QtQuick
import Quickshell
import qs.Common
import qs.Services
import "../Common/HyprWindowRules.js" as HyprWindowRules

Singleton {
    id: root
    readonly property var log: Log.scoped("WindowRulesService")

    readonly property string path: HyprlandService.windowrulesPath
    property var _queue: []
    property bool _running: false

    function _read(cb) {
        Proc.runCommand(null, ["sh", "-c", 'cat "$1" 2>/dev/null || true', "sh", path], (out, code) => {
            try {
                cb("", HyprWindowRules.parse(out, path));
            } catch (e) {
                cb(String(e), []);
            }
        }, 0);
    }

    function _write(rules, cb) {
        if (HyprlandService.guest) {
            cb("the shell writes window rules, not this app");
            return;
        }
        const text = HyprWindowRules.render(rules);
        Proc.runCommand(null, ["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf "%s" "$2" > "$1.tmp" && mv -f "$1.tmp" "$1"', "sh", path, text], (out, code) => {
            if (code !== 0) {
                cb("couldn't write " + path + " (exit " + code + ")");
                return;
            }
            cb("");
        }, 0);
    }

    // Queue one read-modify-write; edit(rules) returns the new rules (or throws).
    function _enqueue(edit, cb) {
        _queue.push({
            "edit": edit,
            "cb": cb
        });
        _next();
    }

    function _next() {
        if (_running || _queue.length === 0)
            return;
        _running = true;
        const job = _queue.shift();
        const done = error => {
            if (error)
                log.warn("window rules:", error);
            if (job.cb)
                job.cb(error || "");
            _running = false;
            _next();
        };
        _read((error, rules) => {
            if (error)
                return done(error);
            let next;
            try {
                next = job.edit(rules);
            } catch (e) {
                return done(String(e));
            }
            _write(next, done);
        });
    }

    function list(cb) {
        _read(cb);
    }

    function add(rule, cb) {
        _enqueue(rules => HyprWindowRules.add(rules, rule), cb);
    }

    function update(id, rule, cb) {
        _enqueue(rules => HyprWindowRules.update(rules, id, rule), cb);
    }

    function remove(id, cb) {
        _enqueue(rules => HyprWindowRules.remove(rules, id), cb);
    }

    function reorder(ids, cb) {
        _enqueue(rules => HyprWindowRules.reorder(rules, ids), cb);
    }
}
