// A folder's live updates (shell/src/Services/FilesDiff.js): what changed between two
// listings, as the file browser applies it in place. Run: node tests/files-diff.mjs
import { readFileSync } from "node:fs";

const { diff } = new Function(readFileSync("shell/src/Services/FilesDiff.js", "utf8").replace(/^\.pragma library\n/, "") + "\nreturn { diff };")();

let fails = 0, count = 0;
function expect(label, got, want) {
  count++;
  if (JSON.stringify(got) === JSON.stringify(want)) console.log("  ok    " + label);
  else { fails++; console.log(`  FAIL  ${label}\n        got:  ${JSON.stringify(got)}\n        want: ${JSON.stringify(want)}`); }
}
const e = (name, size = 1, mtimeMs = 1) => ({ name, size, mtimeMs, mode: "644", isDir: false, isSymlink: false, symlinkBroken: false, owner: "me" });
const names = list => list.map(x => x.name);
// Apply a diff the way DirectoryModel._applyBatch does.
function apply(before, d) {
  const out = before.filter(x => !d.removed.includes(x.name));
  d.added.forEach((x, i) => out.splice(d.addedAt[i], 0, x));
  return out.map(x => d.changed.find(c => c.name === x.name) ?? x);
}

const a = [e("a"), e("c"), e("e")];
expect("nothing changed", diff(a, [e("a"), e("c"), e("e")]).empty, true);

let after = [e("a"), e("b"), e("c"), e("d"), e("e"), e("f")];
let d = diff(a, after);
expect("new files, each where it sorts", [names(d.added), d.addedAt], [["b", "d", "f"], [1, 3, 5]]);
expect("applied, gives the new listing", names(apply(a, d)), names(after));

after = [e("c")];
d = diff(a, after);
expect("removed", d.removed, ["a", "e"]);
expect("applied", names(apply(a, d)), ["c"]);

after = [e("a"), e("c", 99), e("e")];
d = diff(a, after);
expect("changed in place", [d.changed.map(x => x.size), d.added.length, d.removed.length], [[99], 0, 0]);

after = [e("b"), e("c", 5), e("x")];
d = diff(a, after);
expect("all at once", names(apply(a, d)), ["b", "c", "x"]);
expect("...with the change", apply(a, d)[1].size, 5);

// Sorted by date: "a" changed and moved to the end; that's a full re-read.
expect("an entry that moved: read again", diff(a, [e("c"), e("e"), e("a", 1, 9)]), null);

expect("from empty", names(apply([], diff([], [e("x"), e("y")]))), ["x", "y"]);
expect("to empty", apply(a, diff(a, [])), []);

console.log();
if (fails) { console.log(`${fails} of ${count} failed`); process.exit(1); }
console.log(`all ${count} passed`);
