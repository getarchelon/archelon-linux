#!/usr/bin/env bash
# The work behind Archelon Files (system/usr/local/lib/archelon/files-op): copy, move and
# their clashes, the trash and putting things back, archives, search and watching a
# folder. Nothing outside a temp folder is touched (the trash is the temp home's).
# Run: tests/files-op.sh
set -uo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
export HOME=$TMP/home XDG_DATA_HOME=$TMP/home/.local/share XDG_CACHE_HOME=$TMP/home/.cache
mkdir -p "$HOME"
# gio reaches the session's gvfs over D-Bus, which knows the real home: its "trash
# --empty" would empty your own Trash, whatever HOME says. A stand-in writes calls down.
mkdir -p "$TMP/gio-bin"
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >>"%s/gio.log"\n' "$TMP" >"$TMP/gio-bin/gio"
chmod +x "$TMP/gio-bin/gio"
export PATH=$TMP/gio-bin:$PATH
unset DBUS_SESSION_BUS_ADDRESS
op=$root/system/usr/local/lib/archelon/files-op
fails=0; count=0
expect() {
  count=$((count + 1))
  if [[ $2 == "$3" ]]; then echo "  ok    $1"; else fails=$((fails + 1)); printf '  FAIL  %s\n        got:  %s\n        want: %s\n' "$1" "$2" "$3"; fi
}
# The last line's "result", or a key of it.
result() { tail -n1 | python3 -c 'import json,sys; r=json.load(sys.stdin)["result"]; k=sys.argv[1:]; print(json.dumps(r[k[0]] if k else r))' "$@"; }
# What a folder holds, one name a line, sorted (a glob, not ls: shellcheck SC2012).
names() { local f; for f in "$1"/*; do [[ -e $f || -L $f ]] && printf '%s\n' "${f##*/}"; done; }
# How many entries of folder $1 start with $2 (all of them without it, hidden ones too).
count() { local f; shopt -s nullglob dotglob; f=("$1/${2:-}"*); shopt -u nullglob dotglob; echo "${#f[@]}"; }

S=$TMP/src D=$TMP/dest
reset() { rm -rf "$S" "$D"; mkdir -p "$S/folder/inner" "$D"; echo one >"$S/a.txt"; echo two >"$S/folder/b.txt"
          echo three >"$S/folder/inner/c.txt"; ln -s a.txt "$S/link"; }

echo "== copy"
reset
out=$("$op" copy "$D" "$S/a.txt" "$S/folder" "$S/link")
expect "copies files, folders and links" "$(cat "$D/a.txt") $(cat "$D/folder/inner/c.txt") $(readlink "$D/link")" "one three a.txt"
expect "the originals stay" "$(cat "$S/a.txt")" "one"
expect "says what it made (for undo)" "$(result created <<<"$out")" "[\"$D/a.txt\", \"$D/folder\", \"$D/link\"]"
expect "progress reaches the end" "$(grep progress <<<"$out" | tail -n1 | python3 -c 'import json,sys; p=json.load(sys.stdin)["progress"]; print(p["done"] == p["total"], p["files"], p["totalFiles"])')" "True 4 4"

echo "== copy into the same folder"
out=$("$op" copy "$S" "$S/a.txt")
expect "a copy beside it" "$(cat "$S/a (copy).txt")" "one"
out=$("$op" copy "$S" "$S/a.txt")
expect "then a second copy" "$(count "$S" 'a (copy')" "2"

echo "== clashes"
reset; echo old >"$D/a.txt"
out=$(echo skip | "$op" copy "$D" "$S/a.txt")
expect "asks about a clash" "$(grep -c conflict <<<"$out")" "1"
expect "skip keeps the old one" "$(cat "$D/a.txt")" "old"
out=$(echo replace | "$op" copy "$D" "$S/a.txt")
expect "replace" "$(cat "$D/a.txt")" "one"
out=$(echo rename | "$op" copy "$D" "$S/a.txt")
expect "keep both" "$(cat "$D/a (2).txt")" "one"
mkdir -p "$D/folder"; echo mine >"$D/folder/mine.txt"
out=$(echo merge | "$op" copy "$D" "$S/folder")
expect "merge folders" "$(cat "$D/folder/mine.txt") $(cat "$D/folder/b.txt")" "mine two"
reset; echo x >"$D/a.txt"; mkdir -p "$D/folder"; echo y >"$D/folder/b.txt"
out=$(echo "replace all" | "$op" copy "$D" "$S/a.txt" "$S/folder")
expect "an answer for all of them asks once" "$(grep -c conflict <<<"$out") $(cat "$D/a.txt") $(cat "$D/folder/b.txt")" "1 one two"
out=$(echo cancel | "$op" copy "$D" "$S/a.txt")
expect "cancel" "$(result cancelled <<<"$out")" "true"
echo keep >"$D/a.txt"
out=$(printf 'rm -rf /\n' | "$op" copy "$D" "$S/a.txt")
expect "an answer it can't read skips (never replaces)" "$(cat "$D/a.txt")" "keep"
out=$(printf '\n' | "$op" copy "$D" "$S/a.txt")
expect "an empty answer skips" "$(cat "$D/a.txt")" "keep"
reset; mkdir -p "$D/folder/b.txt"; echo precious >"$D/folder/b.txt/keep"
out=$(echo "merge all" | "$op" copy "$D" "$S/folder")
expect "merge all: a file never replaces a folder (it's skipped)" "$(cat "$D/folder/b.txt/keep") $(cat "$D/folder/inner/c.txt")" "precious three"
# A move whose new name is taken between the check and the rename (a sync client, say):
# files-op as a module, with unique() planting a file at the name it picks, once.
reset; echo old >"$D/a.txt"
python3 -I - "$op" "$S/a.txt" "$D/a.txt" <<'PY' >"$TMP/race.out" 2>&1
import importlib.machinery, importlib.util, sys
loader = importlib.machinery.SourceFileLoader("files_op", sys.argv[1])
spec = importlib.util.spec_from_loader("files_op", loader); fo = importlib.util.module_from_spec(spec); loader.exec_module(fo)
real_unique, planted = fo.unique, []
def racing_unique(path, label=None):
    p = real_unique(path, label)
    if not planted:
        planted.append(p); open(p, "w").write("appeared\n")
    return p
fo.unique = racing_unique
t = fo.Transfer(move=True); t.answer_all = "rename"
t.place(sys.argv[2], sys.argv[3])
print(open(planted[0]).read().strip(), t.moved[0][1] != planted[0])
PY
expect "a move never replaces a file that appears at its new name" "$(tail -n1 "$TMP/race.out") $(cat "$D/a.txt")" "appeared True old"

echo "== move"
reset
out=$("$op" move "$D" "$S/a.txt" "$S/folder")
expect "moves" "$(cat "$D/a.txt") $(cat "$D/folder/b.txt") $([[ -e $S/a.txt || -e $S/folder ]] && echo left || echo gone)" "one two gone"
expect "says where (for undo)" "$(result moved <<<"$out")" "[[\"$S/a.txt\", \"$D/a.txt\"], [\"$S/folder\", \"$D/folder\"]]"
reset
out=$("$op" move "$S/folder/inner" "$S/folder")
expect "not into itself" "$(result errors <<<"$out" | grep -c itself) $([[ -d $S/folder ]] && echo kept)" "1 kept"
out=$("$op" move "$S" "$S/a.txt")
expect "onto its own folder: nothing happens" "$(cat "$S/a.txt") $(result errors <<<"$out")" "one []"

echo "== put (undo)"
reset
"$op" put "$S/a.txt" "$S/folder/moved.txt" >/dev/null
out=$("$op" put "$S/folder/moved.txt" "$S/a.txt" "$S/link" "$S/folder/b.txt")
expect "back where it was, never over another" "$(cat "$S/a.txt") $(result errors <<<"$out" | grep -c EEXIST)" "one 1"

echo "== recent"
mkdir -p "$XDG_DATA_HOME"; reset
cat >"$XDG_DATA_HOME/recently-used.xbel" <<XBEL
<?xml version="1.0" encoding="UTF-8"?>
<xbel version="1.0"><bookmark href="file://$S/a.txt" added="2026-01-01T10:00:00Z" modified="2026-01-01T10:00:00Z" visited="2026-01-02T10:00:00Z"/>
<bookmark href="file://$S/gone.txt" visited="2026-01-03T10:00:00Z"/>
<bookmark href="file://$S/folder/b.txt" visited="2026-01-04T10:00:00Z"/></xbel>
XBEL
out=$("$op" recent)
expect "newest first, only what's still there" "$(result items <<<"$out" | python3 -c 'import json,sys; print([i["name"] for i in json.load(sys.stdin)])')" "['b.txt', 'a.txt']"

echo "== trash"
reset
out=$("$op" trash "$S/a.txt" "$S/folder")
T=$XDG_DATA_HOME/Trash
expect "into the trash, with where it came from" "$(names "$T/files" | tr '\n' ' ')$(grep -h ^Path= "$T/info/a.txt.trashinfo")" "a.txt folder Path=$S/a.txt"
echo again >"$S/a.txt"; "$op" trash "$S/a.txt" >/dev/null
expect "a second one with the same name" "$(names "$T/files" | tr '\n' ' ')" "a.2.txt a.txt folder "
out=$("$op" trash-info)
expect "lists it" "$(result items <<<"$out" | python3 -c 'import json,sys; print(sorted(i["original"] for i in json.load(sys.stdin)))')" "['$S/a.txt', '$S/a.txt', '$S/folder']"
out=$("$op" restore a.txt folder)
expect "puts back" "$(cat "$S/a.txt") $(cat "$S/folder/b.txt")" "one two"
"$op" restore a.2.txt >/dev/null
expect "beside one that's back already" "$(cat "$S/a (2).txt")" "again"
"$op" trash "$S/a.txt" >/dev/null; "$op" empty-trash >/dev/null
expect "empty" "$(count "$T/files") $(count "$T/info")" "0 0"
expect "  other disks' trash through gio (the stand-in here, never your own)" "$(grep -c 'trash --empty' "$TMP/gio.log")" "1"

echo "== trash: what can't go, names that escape"
reset
out=$("$op" trash "$HOME")
expect "never your home folder" "$(result errors <<<"$out" | grep -c EPERM) $([[ -d $HOME/.local ]] && echo kept)" "1 kept"
ln -s "$HOME" "$S/homelink"
"$op" trash "$S/homelink" >/dev/null
expect "a link to it is only a link" "$([[ -L $S/homelink ]] && echo there || echo trashed) $([[ -d $HOME/.local ]] && echo kept)" "trashed kept"
"$op" empty-trash >/dev/null
out=$("$op" restore .. . "")
expect "restore: '..', '.' and '' are no trash names" "$(result errors <<<"$out" | grep -o EINVAL | wc -l | tr -d ' ') $([[ -d $T ]] && echo kept)" "3 kept"
mkdir -p "$T/files" "$T/info"
for n in rel dots; do echo planted >"$T/files/$n"; done
printf '[Trash Info]\nPath=planted-here\nDeletionDate=2026-01-01T00:00:00\n' >"$T/info/rel.trashinfo"
printf '[Trash Info]\nPath=%s/x/../../escaped\nDeletionDate=2026-01-01T00:00:00\n' "$S" >"$T/info/dots.trashinfo"
out=$(cd "$S" && "$op" restore rel dots)
expect "restore: a relative or '..' Path= goes nowhere" "$(result errors <<<"$out" | grep -o EINVAL | wc -l | tr -d ' ') $(count "$S" planted) $([[ -e $TMP/escaped ]] && echo escaped || echo stayed)" "2 0 stayed"
"$op" empty-trash >/dev/null

echo "== delete"
reset
"$op" delete "$S/folder" "$S/a.txt" >/dev/null
expect "for good" "$(ls "$S")" "link"
reset; mkdir -p "$TMP/target"; echo precious >"$TMP/target/p.txt"; ln -s "$TMP/target" "$S/dirlink"
"$op" delete "$S/dirlink/" >/dev/null
expect "'link/' deletes the link, not what it points at" "$([[ -L $S/dirlink ]] && echo link-left || echo link-gone) $(cat "$TMP/target/p.txt")" "link-gone precious"
out=$("$op" delete "$HOME" "$HOME/")
expect "never your home folder" "$(result errors <<<"$out" | grep -o EPERM | wc -l | tr -d ' ') $([[ -d $HOME/.local ]] && echo kept)" "2 kept"
# A home of its own, two folders down, so a failure here can't take the test's away.
mkdir -p "$TMP/hp/in/home"; echo mine >"$TMP/hp/in/home/f"
out=$(HOME=$TMP/hp/in/home "$op" delete "$TMP/hp" "$TMP/hp/in"); out2=$(HOME=$TMP/hp/in/home "$op" trash "$TMP/hp")
expect "  nor a folder it is in (/home)" "$(result errors <<<"$out" | grep -o EPERM | wc -l | tr -d ' ') $(result errors <<<"$out2" | grep -o EPERM | wc -l | tr -d ' ') $(cat "$TMP/hp/in/home/f")" "2 1 mine"
mkdir -p "$TMP/hp/beside"
out=$(HOME=$TMP/hp/in/home "$op" delete "$TMP/hp/beside")
expect "  but a folder beside it goes" "$([[ -e $TMP/hp/beside ]] && echo kept || echo gone)" "gone"
rm -rf "$TMP/hp"

echo "== names that could confuse the app"
reset
odd=$'we"ird\nname\\ {"result": 1}'
echo odd >"$S/$odd"
out=$("$op" copy "$D" "$S/$odd")
expect "every line is one JSON object" "$(python3 -c 'import json,sys; [json.loads(l) for l in sys.stdin]; print("ok")' <<<"$out" 2>&1)" "ok"
expect "and the name comes back whole" "$(result created <<<"$out" | python3 -c 'import json,sys; print(json.load(sys.stdin)[0] == sys.argv[1])' "$D/$odd")" "True"
echo dash >"$S/-rf"
out=$("$op" trash "$S/-rf"); out2=$("$op" delete "$D/$odd")
expect "names starting with '-'" "$([[ -e $S/-rf || -e $D/$odd ]] && echo left || echo gone)" "gone"
"$op" empty-trash >/dev/null

echo "== apps"
out=$("$op" set-default $'x.desktop\nimage/png=evil.desktop' "$S/a.txt" 2>&1)
expect "set-default takes only a desktop file id" "$(result errors <<<"$out" | grep -c ENOENT)" "1"
out=$("$op" set-default ../../evil.desktop "$S/a.txt" 2>&1)
expect "  no paths" "$(result errors <<<"$out" | grep -c ENOENT)" "1"
out=$("$op" open-with --help.desktop "$S/a.txt" 2>&1)
expect "open-with too" "$(result errors <<<"$out" | grep -c ENOENT)" "1"
mkdir -p "$XDG_DATA_HOME/applications"
printf '[Desktop Entry]\nType=Application\nName=Foo Bär\nExec=foo %%f\n' >"$XDG_DATA_HOME/applications/wine-Programs-Foo Bär.desktop"
out=$("$op" open-with "wine-Programs-Foo Bär.desktop" "$S/a.txt" 2>&1); sleep 0.3
expect "  but an installed app whose id has a space or an accent opens (Wine names them so)" "$(result errors <<<"$out") $(grep -c 'launch -- .*Foo Bär.desktop' "$TMP/gio.log")" "[] 1"

echo "== archives"
if command -v bsdtar >/dev/null; then
  reset
  out=$("$op" compress "$D/pack.zip" "$S/a.txt" "$S/folder")
  expect "compress" "$(result created <<<"$out")" "[\"$D/pack.zip\"]"
  out=$("$op" extract "$D/pack.zip")
  expect "extract several into a folder" "$(cat "$D/pack/folder/inner/c.txt")" "three"
  "$op" compress "$D/one.tar.gz" "$S/folder" >/dev/null; mkdir -p "$D/x"; mv "$D/one.tar.gz" "$D/x/"
  out=$("$op" extract "$D/x/one.tar.gz")
  expect "one folder inside: just that folder" "$(result created <<<"$out")" "[\"$D/x/folder\"]"

  echo "== archives: hostile ones"
  # Archives an attacker would make, built with Python's tarfile and zipfile.
  A=$TMP/arch; V=$TMP/victim; rm -rf "$A" "$V"; mkdir -p "$A" "$V"; echo secret >"$V/v.txt"
  python3 -I - "$A" "$V/v.txt" <<'PY'
import io, sys, tarfile, zipfile
out, victim = sys.argv[1], sys.argv[2]
def tar(name, entries):
    with tarfile.open(f"{out}/{name}", "w") as t:
        for e in entries:
            n, kind, extra = e[0], e[1], (e[2] if len(e) > 2 else b"x")
            ti = tarfile.TarInfo(n)
            if kind == "f":
                ti.size = len(extra); t.addfile(ti, io.BytesIO(extra))
            elif kind == "d":
                ti.type = tarfile.DIRTYPE; ti.mode = extra; t.addfile(ti)
            elif kind == "fifo":
                ti.type = tarfile.FIFOTYPE; t.addfile(ti)
            else:
                ti.type = tarfile.SYMTYPE if kind == "l" else tarfile.LNKTYPE
                ti.linkname = extra; t.addfile(ti)
# Paths that climb out, absolute paths, hard links to a file outside: bsdtar refuses them.
tar("climb.tar", [("ok.txt", "f"), ("../../climbed.txt", "f"), ("/tmp/files-op-abs.txt", "f"),
                  ("hard", "h", victim), ("hard2", "h", "../victim/v.txt")])
# Links out, written into and through: what bsdtar lets by, and files-op takes out.
tar("links.tar", [("pkg/", "d", 0o755),("pkg/ok.txt", "f", b"fine"), ("pkg/in", "l", "ok.txt"),
                  ("pkg/hard", "h", "pkg/ok.txt"), ("pkg/out", "l", "../../victim"),
                  ("pkg/abs", "l", "/etc/passwd"), ("pkg/up", "l", "../pkg/ok.txt"),
                  ("pkg/dot", "l", "."), ("pkg/sneaky", "l", "dot/../x"), ("pkg/fifo", "fifo")])
tar("through.tar", [("lnk", "l", "../victim"), ("lnk/v.txt", "f", b"overwritten")])
# Folders it may not write or even enter once unpacked.
tar("ro.tar", [("ro/", "d", 0o555), ("ro/ok", "f"), ("ro/out", "l", "../../victim")])
tar("locked.tar", [("locked/", "d", 0), ("locked/big", "f", b"\0" * (2 << 20))])
# A lone link: inside the temp folder "lone-target" is a sibling that isn't there; lifted
# beside the archive it would be the real lone-target there.
tar("lone.tar", [("evil", "l", "lone-target")])
# A refused entry, then a name holding ": " that's only a progress line.
tar("colon.tar", [("../../colon-out.txt", "f"), ("Meeting: notes.txt", "f")])
with zipfile.ZipFile(f"{out}/climb.zip", "w") as z:
    z.writestr("../../zipclimbed.txt", "x"); z.writestr("ok.txt", "y")
with zipfile.ZipFile(f"{out}/bomb.zip", "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("zeros", b"\0" * (8 << 20))
with zipfile.ZipFile(f"{out}/many.zip", "w") as z:
    for i in range(60): z.writestr(f"f{i}", "")
with zipfile.ZipFile(f"{out}/deep.zip", "w") as z:
    z.writestr("/".join(["d"] * 40) + "/f", "")
PY
  leftovers() { find "$A" -maxdepth 1 -name '.extracting-*' | wc -l | tr -d ' '; }
  out=$("$op" extract "$A/climb.tar" "$A/climb.zip")
  expect "climbing out, absolute, hard links out: refused" "$(result errors <<<"$out" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))') $(result created <<<"$out")" "2 []"
  expect "  and says why (bsdtar's reason, not its last line)" "$(result errors <<<"$out" | python3 -c 'import json,sys; print(all(": " in e["error"] for e in json.load(sys.stdin)))')" "True"
  expect "  nothing written outside, nothing left behind" "$(( $(count "$TMP" climbed) + $(count "$TMP" zipclimbed) ))$([[ -e /tmp/files-op-abs.txt ]] && echo ' abs') $(cat "$V/v.txt") $(leftovers)" "0 secret 0"
  out=$("$op" extract "$A/through.tar")
  expect "never through a link" "$(cat "$V/v.txt") $(result created <<<"$out") $(leftovers)" "secret [] 0"
  out=$("$op" extract "$A/links.tar")
  P=$A/pkg
  expect "links leading out are taken out" "$(names "$P" | tr '\n' ' ')" "dot hard in ok.txt "
  expect "  links inside stay, and work" "$(cat "$P/in") $(cat "$P/hard")" "fine fine"
  expect "  and it says what it left out" "$(result errors <<<"$out" | python3 -c 'import json,sys; print(json.load(sys.stdin)[0]["error"])')" "Left out 4 links leading outside it, 1 device files or pipes"
  out=$("$op" extract "$A/ro.tar")
  expect "a read-only folder: the link out still goes, the folder stays read-only" "$(ls "$A/ro") $(stat -c %a "$A/ro" 2>/dev/null || stat -f %Lp "$A/ro")" "ok 555"
  chmod 755 "$A/ro"; rm -rf "$A/ro"
  out=$(FILES_OP_EXTRACT_MAX_BYTES=1000000 "$op" extract "$A/locked.tar")
  expect "too big inside a folder it can't enter: still cleaned up" "$(result errors <<<"$out" | grep -c EFBIG) $(leftovers)" "1 0"
  out=$(FILES_OP_EXTRACT_MAX_BYTES=1000000 "$op" extract "$A/bomb.zip")
  expect "a zip bomb: stopped at the size limit" "$(result errors <<<"$out" | grep -c EFBIG) $(result created <<<"$out") $(leftovers) $(count "$A" zeros)" "1 [] 0 0"
  out=$(FILES_OP_EXTRACT_MAX_ENTRIES=50 "$op" extract "$A/many.zip")
  expect "  at the file count" "$(result errors <<<"$out" | grep -c 'too many') $(result created <<<"$out") $(leftovers)" "1 [] 0"
  out=$(FILES_OP_EXTRACT_MAX_DEPTH=20 "$op" extract "$A/deep.zip")
  expect "  at the folder depth" "$(result errors <<<"$out" | grep -c 'too deep') $(result created <<<"$out") $(leftovers)" "1 [] 0"
  out=$("$op" extract "$A/bomb.zip")
  expect "  and under the default limits it unpacks" "$(result created <<<"$out")" "[\"$A/zeros\"]"
  echo secret >"$A/lone-target"
  out=$("$op" extract "$A/lone.tar")
  expect "a lone link isn't lifted out beside the archive (it'd point elsewhere there)" "$([[ -L $A/evil ]] && echo lifted || echo kept-in) $(result created <<<"$out")" "kept-in [\"$A/lone\"]"
  out=$("$op" extract "$A/colon.tar")
  expect "the error is bsdtar's reason, not a name holding ': '" "$(result errors <<<"$out" | python3 -c 'import json,sys; print(json.load(sys.stdin)[0]["error"])' | grep -c "Path contains")" "1"
  out=$(umask 022; "$op" extract "$A/many.zip")
  expect "the folder of several entries has your umask's mode (not mkdtemp's 0700)" "$(stat -c %a "$A/many" 2>/dev/null || stat -f %Lp "$A/many")" "755"
  out=$(FILES_OP_EXTRACT_MAX_BYTES=lots FILES_OP_THUMB_TIMEOUT=20s FILES_OP_SEARCH_DEPTH=-1 "$op" extract "$A/climb.zip")
  expect "settings that aren't numbers fall back to the defaults (no traceback)" "$(result errors <<<"$out" | grep -c 'Path contains')" "1"
  out=$(FILES_OP_EXTRACT_MAX_ENTRIES=2 "$op" extract "$A/climb.tar")
  expect "entries bsdtar refused don't count as files (the reason is the refusal, not 'too many')" "$(result errors <<<"$out" | grep -c 'Path contains') $(result errors <<<"$out" | grep -c 'too many')" "1 0"
  # A nearly full disk, and a reason found just as bsdtar finished: files-op as a module,
  # with statvfs saying 200 MB free, then with run_streaming reporting a late reason.
  cp "$A/many.zip" "$A/tight.zip"; cp "$A/many.zip" "$A/late.zip"
  python3 -I - "$op" "$A" <<'PY' >"$TMP/extract.out" 2>&1
import importlib.machinery, importlib.util, os, sys
loader = importlib.machinery.SourceFileLoader("files_op", sys.argv[1])
spec = importlib.util.spec_from_loader("files_op", loader); fo = importlib.util.module_from_spec(spec); loader.exec_module(fo)
A = sys.argv[2]
real_statvfs = os.statvfs
calls = []
class Tight:   # 200 MB free at first, 1 MB less each time it's asked, as the archive lands
    f_frsize = 4096
    def __init__(self, p):
        calls.append(p)
        self.f_bavail = ((200 << 20) - (len(calls) - 1) * (1 << 20)) // 4096
fo.os.statvfs = Tight
fo.cmd_extract([f"{A}/tight.zip"])
fo.os.statvfs = real_statvfs
real_run = fo.run_streaming
fo.run_streaming = lambda *a, **k: real_run(*a, **k)[:2] + ("It unpacks to more than 1 MB",)
fo.cmd_extract([f"{A}/late.zip"])
PY
  expect "200 MB free still takes an archive that fits (not 'would fill the disk')" "$(grep result "$TMP/extract.out" | head -1 | result created)" "[\"$A/tight\"]"
  expect "a reason found as bsdtar finished well doesn't throw the result away" "$(grep result "$TMP/extract.out" | tail -1 | result created) $(count "$A/late")" "[\"$A/late\"] 60"
  mkdir -p "$A/ro"; cp "$A/many.zip" "$A/ro/"; chmod 555 "$A/ro"
  out=$("$op" extract "$A/ro/many.zip" 2>&1)
  expect "a folder it can't write: an error, not a crash" "$(result errors <<<"$out" | grep -c EACCES)" "1"
  chmod 755 "$A/ro"
  mkfifo "$A/fifo.zip"
  out=$("$op" extract "$A/fifo.zip")
  expect "a FIFO named like an archive isn't read" "$(result errors <<<"$out" | grep -c EINVAL)" "1"

  echo "== archives: odd names, big folders"
  reset; echo at >"$S/@a.txt"
  out=$("$op" compress "$D/at.zip" "$S/@a.txt")
  expect "a file named '@...' is the file (not an archive to read)" "$(result created <<<"$out") $(bsdtar -xOf "$D/at.zip")" "[\"$D/at.zip\"] at"
  mkdir -p "$S/many"; for i in $(seq 1 6000); do : >"$S/many/a-longish-file-name-number-$i"; done
  "$op" compress "$D/many.zip" "$S/many" >"$TMP/c.out" & pid=$!
  for _ in $(seq 1 300); do kill -0 $pid 2>/dev/null || break; sleep 0.1; done
  if kill -0 $pid 2>/dev/null; then kill $pid; fi; wait $pid 2>/dev/null
  expect "thousands of files don't fill bsdtar's pipe" "$(result created <"$TMP/c.out")" "[\"$D/many.zip\"]"
  out=$("$op" extract "$D/many.zip")
  expect "  and come back" "$(count "$D/many") $(grep -c progress <<<"$out" | awk '{print ($1 > 0)}')" "6000 1"
  # A "download" of 200 MB lands on the same disk meanwhile: it isn't the archive's size.
  ( for i in 1 2 3 4; do dd if=/dev/zero of="$D/download$i" bs=1048576 count=50 2>/dev/null; done ) & dl=$!
  out=$(FILES_OP_EXTRACT_MAX_BYTES=20000000 "$op" extract "$D/many.zip")
  wait $dl; rm -f "$D"/download*
  expect "  the size limit counts what the archive wrote, not the disk's other writes" "$(result errors <<<"$out") $(count "$D/many (2)")" "[] 6000"
else
  echo "  skip  no bsdtar"
fi

echo "== du, search"
reset
out=$("$op" du "$S")
expect "counts" "$(result files <<<"$out") $(result dirs <<<"$out")" "4 2"
out=$("$op" search "$S" B.TX)
expect "search, any case, in subfolders" "$(grep found <<<"$out" | python3 -c 'import json,sys; print([f["path"] for l in sys.stdin for f in json.loads(l)["found"]])')" "['$S/folder/b.txt']"
touch "$S/.secret-b.txt"
out=$("$op" search "$S" "*.txt" --hidden)
expect "a pattern, hidden files too" "$(result count <<<"$out")" "4"
mkdir -p "$S/loop"; ln -s .. "$S/loop/up"; ln -s "$S" "$S/loop/abs"
mkdir -p "$S/d1/d2/d3/d4"; touch "$S/d1/d2/d3/d4/deepfile"
out=$("$op" search "$S" deepfile)
expect "links (a loop) aren't followed" "$(result count <<<"$out")" "1"
out=$(FILES_OP_SEARCH_DEPTH=2 "$op" search "$S" deepfile)
expect "nor deeper than the limit" "$(result count <<<"$out")" "0"

echo "== thumbnails"
reset; mkdir -p "$TMP/bin"; printf '%%PDF-1.4 not really\n' >"$S/doc.pdf"
thumbs() { find "$XDG_CACHE_HOME/thumbnails" -type f 2>/dev/null | sort | tr '\n' ' '; }
stub() { printf '#!/bin/sh\n%s\n' "$1" >"$TMP/bin/pdftoppm"; chmod +x "$TMP/bin/pdftoppm"; }
# pdftoppm ... PATH PREFIX writes PREFIX.png. A stub's body is the stand-in script itself,
# so its $a and $p are meant to reach it unexpanded (SC2016).
# shellcheck disable=SC2016
stub 'for a; do p=$a; done; printf "\\211PNG half" >"$p.png"; exit 1'
out=$(PATH=$TMP/bin:$PATH "$op" thumb 128 "$S/doc.pdf")
expect "a helper that fails: no thumbnail, no temp file" "$(result results <<<"$out") $(thumbs)" "[] "
stub 'sleep 30'
start=$(date +%s); out=$(PATH=$TMP/bin:$PATH FILES_OP_THUMB_TIMEOUT=1 "$op" thumb 128 "$S/doc.pdf"); took=$(( $(date +%s) - start ))
expect "one that hangs is stopped at the timeout" "$(result results <<<"$out") $(thumbs) $((took < 10))" "[]  1"
# shellcheck disable=SC2016
stub 'for a; do p=$a; done; printf "not a png" >"$p.png"; exit 0'
out=$(PATH=$TMP/bin:$PATH "$op" thumb 128 "$S/doc.pdf")
expect "output that isn't a PNG isn't kept" "$(result results <<<"$out") $(thumbs)" "[] "
# shellcheck disable=SC2016
stub 'for a; do p=$a; done; printf "\\211PNG\\r\\n\\032\\nrest" >"$p.png"'
out=$(PATH=$TMP/bin:$PATH "$op" thumb 128 "$S/doc.pdf")
expect "a good one is" "$(result results <<<"$out" | grep -c thumbnail) $(thumbs | wc -w | tr -d ' ')" "1 1"
cache=$(dirname "$(thumbs | awk '{print $1}')"); rm -f "${cache:?}"/*; chmod 555 "$cache"
printf '%%PDF-1.4 two\n' >"$S/two.pdf"
out=$(PATH=$TMP/bin:$PATH "$op" thumb 128 "$S/doc.pdf" "$S/two.pdf" 2>&1)
expect "a thumbnail cache it can't write: no thumbnails, but still an answer (no traceback)" "$(result results <<<"$out") $(grep -c Traceback <<<"$out")" "[] 0"
chmod 755 "$cache"
rm -rf "${TMP:?}/bin"

echo "== watch"
if [[ $(uname) == Linux ]]; then
  reset
  nlS=$S/$'two\nlines'; mkdir -p "$nlS" "$S/after-long" "$S/next"
  json() { python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$1"; }
  # Two FIFOs rather than coproc, so bash 3.2 (macOS) can still read this file.
  mkfifo "$TMP/w.in" "$TMP/w.out"
  "$op" watch <"$TMP/w.in" >"$TMP/w.out" & wpid=$!
  exec 7>"$TMP/w.in" 8<"$TMP/w.out"
  printf 'add %s\n' "$(python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$S")" >&7
  printf 'add %s\n' "$(python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$nlS")" >&7
  printf 'add "not json\n\n%s\n' "garbage" >&7; sleep 0.3
  touch "$S/new"
  read -r -t 3 changed <&8
  expect "says when a folder changes (as a JSON string)" "${changed:-}" "\"$S\""
  touch "$nlS/new"
  read -r -t 3 changed <&8
  expect "a folder with a newline in its name is one line" "$(python3 -c 'import json,sys; print(json.loads(sys.argv[1]) == sys.argv[2])' "${changed:-0}" "$nlS")" "True"
  # Over 1 MiB with no newline is dropped; what follows, to the newline, is still that line.
  python3 -c 'import sys; sys.stdout.write("a" * ((1 << 20) + 1)); sys.stdout.flush()' >&7; sleep 0.5
  printf 'add %s\n' "$(json "$S/after-long")" >&7
  printf 'add %s\n' "$(json "$S/next")" >&7; sleep 0.3
  touch "$S/after-long/new"; sleep 0.2; touch "$S/next/new"
  read -r -t 3 changed <&8
  expect "the rest of a line too long to be a command isn't one" "${changed:-}" "$(json "$S/next")"
  exec 7>&-; wait "$wpid" 2>/dev/null
  expect "ends when the app goes (bad lines didn't stop it before)" "$?" "0"
  exec 8<&-
fi

echo "== archelon-files"
# quickshell is a stand-in: Files "runs", and each ipc call is written down.
mkdir -p "$TMP/qs/bin" "$TMP/qs/ui"; touch "$TMP/qs/ui/files.qml"
cat >"$TMP/qs/bin/quickshell" <<'QS'
#!/bin/sh
case $1 in
  list) [ -e "$QS_RUNNING" ] && echo "Instance x" ;;
  ipc) shift 6; printf '[%s]\n' "$@" >>"$QS_LOG" ;;
  *) [ -e /proc/$$/fd/9 ] && : >"$QS_RUNNING.lock-held"; : >"$QS_RUNNING" ;;
esac
QS
chmod +x "$TMP/qs/bin/quickshell"
af=$root/system/usr/local/bin/archelon-files
export QS_LOG=$TMP/qs/log QS_RUNNING=$TMP/qs/running
: >"$QS_RUNNING"
(cd "$S" && PATH=$TMP/qs/bin:$PATH ARCHELON_SHELL_DIR=$TMP/qs/ui "$af" rel "-x://y" "file:///a%20b" $'new\nline' "dl/https://site" "sftp+x.y-z://h/p" 2>/dev/null)
expect "relative, '-x://' and 'dl/https://' (paths), URIs as they are, newline paths left out" "$(tr '\n' ' ' <"$QS_LOG")" "[$S/rel] [$S/-x://y] [file:///a%20b] [$S/dl/https://site] [sftp+x.y-z://h/p] "
if command -v flock >/dev/null && command -v setsid >/dev/null; then
  rm -f "$QS_RUNNING"
  (unset XDG_RUNTIME_DIR; PATH=$TMP/qs/bin:$PATH ARCHELON_SHELL_DIR=$TMP/qs/ui "$af" >/dev/null 2>&1)
  expect "without XDG_RUNTIME_DIR the lock is in your cache, not /tmp" "$([[ -e $XDG_CACHE_HOME/archelon-files.lock ]] && echo cache)" "cache"
  rm -f "$QS_RUNNING"; mkdir -p "$TMP/ro-cache"; chmod 555 "$TMP/ro-cache"
  (unset XDG_RUNTIME_DIR; XDG_CACHE_HOME=$TMP/ro-cache/sub PATH=$TMP/qs/bin:$PATH ARCHELON_SHELL_DIR=$TMP/qs/ui "$af" >/dev/null 2>&1); rc=$?
  expect "  a lock folder it can't make: Files still starts (just without the lock)" "$rc $([[ -e $QS_RUNNING ]] && echo started)" "0 started"
  chmod 755 "$TMP/ro-cache"
  expect "Files doesn't inherit the lock (or every later launch waits 5 s)" "$([[ -e $QS_RUNNING.lock-held ]] && echo held || echo free)" "free"
fi

echo
if ((fails)); then echo "$fails of $count failed"; exit 1; fi
echo "all $count passed"
