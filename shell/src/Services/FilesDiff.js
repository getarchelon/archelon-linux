.pragma library

// What changed in a folder between two listings, in the form the file browser's
// DirectoryModel applies in place (a "batch"): the names that went, the entries that
// changed where they are, and the new ones with the index each takes. The view keeps its
// scroll and selection that way. null when that can't describe it (an entry moved in the
// sort order, say); the browser then reads the whole folder again.
// Both lists are what the browser shows: filtered and sorted the same way.

function _same(a, b) {
    return a.size === b.size && a.mtimeMs === b.mtimeMs && a.mode === b.mode && a.isDir === b.isDir
        && a.isSymlink === b.isSymlink && a.symlinkBroken === b.symlinkBroken && a.owner === b.owner;
}

function diff(before, after) {
    const old = new Map(before.map(e => [e.name, e]));
    const now = new Map(after.map(e => [e.name, e]));
    const removed = before.filter(e => !now.has(e.name)).map(e => e.name);
    const changed = after.filter(e => old.has(e.name) && !_same(old.get(e.name), e));
    const added = [];
    const addedAt = [];
    const order = before.filter(e => now.has(e.name)).map(e => e.name);
    after.forEach((e, i) => {
        if (old.has(e.name))
            return;
        order.splice(i, 0, e.name);
        added.push(e);
        addedAt.push(i);
    });
    if (order.length !== after.length || order.some((name, i) => name !== after[i].name))
        return null;
    if (removed.length === 0 && changed.length === 0 && added.length === 0)
        return { "removed": [], "changed": [], "added": [], "addedAt": [], "empty": true };
    return { "removed": removed, "changed": changed, "added": added, "addedAt": addedAt, "empty": false };
}
