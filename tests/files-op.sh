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

echo "== delete"
reset
"$op" delete "$S/folder" "$S/a.txt" >/dev/null
expect "for good" "$(ls "$S")" "link"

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

echo "== watch"
if [[ $(uname) == Linux ]]; then
  reset
  coproc W { "$op" watch; }
  echo "add $S" >&"${W[1]}"; sleep 0.3
  touch "$S/new"
  read -r -t 3 changed <&"${W[0]}"
  expect "says when a folder changes" "${changed:-}" "$S"
  wfd=${W[1]}; exec {wfd}>&-; wait "$W_PID" 2>/dev/null
  expect "ends when the app goes" "$?" "0"
fi

echo
if ((fails)); then echo "$fails of $count failed"; exit 1; fi
echo "all $count passed"
