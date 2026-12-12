#!/usr/bin/env bash
# archelon-update following signed releases, against a made-up origin in a temp folder:
# moves to a release signed by the trusted key; refuses one signed by another key, an
# unsigned tag, and a release that swaps the key for its own; follows a key rotation the
# old key signed; trusts the first key once on an install that had none; turns a copy
# without git history into a checkout; --status; --follow main.
# Run: tests/releases.sh
# shellcheck disable=SC2016
set -uo pipefail
SRC=$(cd "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
export HOME=$TMP/home XDG_CONFIG_HOME=$TMP/home/.config XDG_STATE_HOME=$TMP/home/.local/state \
  XDG_CACHE_HOME=$TMP/home/.cache XDG_DATA_HOME=$TMP/home/.local/share XDG_RUNTIME_DIR=$TMP/run \
  GIT_CONFIG_GLOBAL=$TMP/gitconfig GIT_CONFIG_NOSYSTEM=1
unset HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS ARCHELON_DIR ARCHELON_FOLLOW
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" "$TMP/bin" "$TMP/no-migrations"
printf '[user]\n\tname = Test\n\temail = test@example.com\n[init]\n\tdefaultBranch = main\n[advice]\n\tdetachedHead = false\n' > "$GIT_CONFIG_GLOBAL"
printf '#!/bin/sh\ncase " $* " in *" /usr/"*|*" /etc/"*) exit 0 ;; esac\nexec "$@"\n' > "$TMP/bin/fake-sudo"
chmod +x "$TMP/bin/fake-sudo"
export ARCHELON_SNAPPER_CONFIG=$TMP/no-snapper-config   # never snapshot the machine running this
export ARCHELON_SUDO=$TMP/bin/fake-sudo ARCHELON_OS_RELEASE=$TMP/os-release ARCHELON_SELF=$TMP/self \
  MIGRATIONS_DIR=$TMP/no-migrations MIGRATION_STATE=$TMP/m/user MIGRATION_SYSTEM_STATE=$TMP/m/system \
  MIGRATION_LEGACY_STATE=$TMP/m/old MIGRATION_LEGACY_SYSTEM_STATE=$TMP/m/oldsys
# On an Archelon machine the updater rebuilds the shell: into the temp folder, from fonts
# already "cached", so nothing is downloaded.
export ARCHELON_SHELL_DEST=$TMP/shell-dest
FONTS=$(sed -n 's/^FONTS_SHA=//p' "$SRC/shell/build.sh")
mkdir -p "$XDG_CACHE_HOME/archelon/shell-fonts-$FONTS" && touch "$XDG_CACHE_HOME/archelon/shell-fonts-$FONTS/.complete"

FAILS=0 COUNT=0
flat() { tr "\n" " " | sed "s/ $//"; }
expect() {   # expect LABEL GOT WANT
  COUNT=$((COUNT + 1))
  if [[ $2 == "$3" ]]; then printf '  ok    %s\n' "$1"
  else printf '  FAIL  %s\n        got:  %s\n        want: %s\n' "$1" "$2" "$3"; FAILS=$((FAILS + 1)); fi
}
for k in k1 k2 k3; do ssh-keygen -q -t ed25519 -N '' -C "$k" -f "$TMP/$k"; done
signers() { for k in "$@"; do echo "archelon-releases namespaces=\"git\" $(cut -d' ' -f1,2 "$TMP/$k.pub")"; done; }

# The origin: this repo's files (as they are now, committed or not), as a working repo
# that publishes to a bare one.
W=$TMP/work
mkdir -p "$W"
(cd "$SRC" && git ls-files -co --exclude-standard -z | xargs -0 tar -cf - 2>/dev/null) | tar -C "$W" -xf -
git -C "$W" init -q
release() {   # release VERSION KEY|unsigned [file-to-add]
  echo "$1" > "$W/VERSION"
  [[ -n ${3:-} ]] && echo "$1" > "$W/$3"
  git -C "$W" add -A && git -C "$W" commit -q -m "Archelon $1"
  case $2 in
    unsigned) git -C "$W" tag "v$1" ;;
    *) git -C "$W" -c gpg.format=ssh -c user.signingkey="$TMP/$2.pub" tag -s "v$1" -m "Archelon $1" ;;
  esac
  git -C "$W" push -q origin main "v$1" 2>/dev/null
}
git init -q --bare "$TMP/origin.git"
git -C "$W" remote add origin "$TMP/origin.git"
rm -f "$W/keys/release-signers"
release 7.0.0 unsigned                          # an install from before release keys
mkdir -p "$W/keys" && signers k1 > "$W/keys/release-signers"
release 8.0.0 k1
export ARCHELON_URL=$TMP/origin                 # the updater adds .git for a fresh copy

I=$TMP/install
git clone -q "$TMP/origin.git" "$I" && git -C "$I" checkout -q --detach v8.0.0
update() { ARCHELON_DIR=$1 "$1/system/usr/local/bin/archelon-update" --no-upgrade "${@:2}" </dev/null >"$TMP/out" 2>&1; }
at() { echo "$(cat "$1/VERSION") $(git -C "$1" describe --tags --exact-match 2>/dev/null)"; }

echo "== a new release, signed by the trusted key"
release 9.0.0 k1 new-in-9
update "$I"; st=$?
expect "update exits 0" "$st" 0
expect "moved to v9.0.0" "$(at "$I")" "9.0.0 v9.0.0"
expect "says the signature was checked" "$(grep -c 'signature checked' "$TMP/out")" 1
expect "the release's files are there" "$(cat "$I/new-in-9")" 9.0.0

echo "== --status"
release 9.0.1 k1
st_json=$(ARCHELON_DIR=$I "$I/system/usr/local/bin/archelon-update" --status)
expect "says a newer release is there, following releases" \
  "$(python3 -c 'import json,sys; j=json.loads(sys.argv[1]); print(j["latest"], j["behind"] > 0, j["follow"], repr(j["warning"]))' "$st_json")" "9.0.1 True releases ''"
update "$I"
expect "and takes it" "$(at "$I")" "9.0.1 v9.0.1"

echo "== refused: another key, an unsigned tag, a release that brings its own key"
release 9.1.0 k2
update "$I"; st=$?
expect "signed by another key: stays, exits 0" "$st $(at "$I")" "0 9.0.1 v9.0.1"
expect "and says why" "$(grep -c 'not moving to the newest release' "$TMP/out")" 1
st_json=$(ARCHELON_DIR=$I "$I/system/usr/local/bin/archelon-update" --status)
expect "--status warns" "$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["warning"] != "")' "$st_json")" True
release 9.2.0 unsigned
update "$I"
expect "an unsigned tag: stays" "$(at "$I")" "9.0.1 v9.0.1"
signers k2 > "$W/keys/release-signers"
release 9.3.0 k2
update "$I"
expect "a release that swaps in its own key: stays" "$(at "$I")" "9.0.1 v9.0.1"

echo "== a key rotation the trusted key signed"
signers k1 k3 > "$W/keys/release-signers"
release 9.4.0 k1
update "$I"
expect "the release adding the new key (signed by the old one)" "$(at "$I")" "9.4.0 v9.4.0"
release 9.5.0 k3
update "$I"
expect "then a release signed by the new key" "$(at "$I")" "9.5.0 v9.5.0"

echo "== an install from before release keys trusts the first one once"
I7=$TMP/install7
git clone -q "$TMP/origin.git" "$I7" && git -C "$I7" checkout -q --detach v7.0.0
cp "$SRC/system/usr/local/bin/archelon-update" "$I7/system/usr/local/bin/"   # the new updater, the old repo
cp "$SRC/lib/releases.sh" "$I7/lib/"
update "$I7"; st=$?
expect "moves to the newest release it can verify by its own key" "$st $(at "$I7")" "0 9.5.0 v9.5.0"
expect "and says it trusted a key for the first time" "$(grep -c 'trusting Archelon.s release key for the first time' "$TMP/out")" 1

echo "== a copy without git history (the USB image)"
F=$TMP/fresh
O=$TMP/older-copy
mkdir -p "$O" && git -C "$I" archive v9.4.0 | tar -C "$O" -xf -
cp "$SRC/system/usr/local/bin/archelon-update" "$O/system/usr/local/bin/"
st_json=$(ARCHELON_DIR=$O "$O/system/usr/local/bin/archelon-update" --status)
expect "--status on an older copy: the newer release is there, an update is needed" \
  "$(python3 -c 'import json,sys; j=json.loads(sys.argv[1]); print(j["version"], j["latest"], j["behind"] > 0, j["needed"])' "$st_json")" "9.4.0 9.5.0 True True"
mkdir -p "$F" && git -C "$I" archive v9.5.0 | tar -C "$F" -xf -
st_json=$(ARCHELON_DIR=$F "$F/system/usr/local/bin/archelon-update" --status)
expect "--status on a copy of the newest: nothing newer" \
  "$(python3 -c 'import json,sys; j=json.loads(sys.argv[1]); print(j["latest"], j["behind"])' "$st_json")" "9.5.0 0"
mkdir -p "$F/prebuilt" && echo keep > "$F/prebuilt/shell.key"
update "$F"
expect "becomes a checkout of its release" "$(at "$F")" "9.5.0 v9.5.0"
expect "ignored files like prebuilt/ stay" "$(cat "$F/prebuilt/shell.key" 2>/dev/null)" keep

echo "== cut off (kill -9): mid-fetch, mid-checkout, before the first commit"
LOCK=$XDG_STATE_HOME/archelon/update.pid
REALGIT=$(command -v git)
mkdir -p "$TMP/gitwrap"
# A git that, once, leaves what a killed git leaves, and kills the updater with it.
cat > "$TMP/gitwrap/git" <<EOF
#!/bin/sh
r=\$2
case " \$* " in
  *" fetch "*)
    if [ -e "$TMP/cut-fetch" ]; then
      rm -f "$TMP/cut-fetch"
      : > "\$r/.git/refs/tags/\$(cat "$TMP/cut-tag").lock"
      kill -9 "\$(cat "$LOCK")"; exit 137
    fi ;;
  *" checkout -q --detach v"*)
    if [ -e "$TMP/cut-checkout" ]; then
      rm -f "$TMP/cut-checkout"
      for a; do t=\$a; done
      "$REALGIT" -C "\$r" show "\$t:VERSION" > "\$r/VERSION"
      "$REALGIT" -C "\$r" show "\$t:new-in-97" > "\$r/new-in-97"
      : > "\$r/.git/index.lock"
      kill -9 "\$(cat "$LOCK")"; exit 137
    fi ;;
esac
exec "$REALGIT" "\$@"
EOF
chmod +x "$TMP/gitwrap/git"
# How many tag locks git left (a glob, not ls: shellcheck SC2012).
tag_locks() { local f; shopt -s nullglob; f=("$1"/.git/refs/tags/*.lock); shopt -u nullglob; echo "${#f[@]}"; }
status_field() { ARCHELON_DIR=$I "$I/system/usr/local/bin/archelon-update" --status | python3 -c "import json,sys; print(json.load(sys.stdin)[sys.argv[1]])" "$1"; }

release 9.6.0 k3
echo v9.6.0 > "$TMP/cut-tag"; touch "$TMP/cut-fetch"
PATH=$TMP/gitwrap:$PATH update "$I"; st=$?
expect "killed mid-fetch: stays, its lock left behind" "$st $(at "$I") $(tag_locks "$I")" "137 9.5.0 v9.5.0 1"
expect "--status: unfinished" "$(status_field unfinished)" True
update "$I"; st=$?
expect "the next run clears the lock and moves" "$st $(at "$I") $(tag_locks "$I")" "0 9.6.0 v9.6.0 0"
expect "--status: finished" "$(status_field unfinished)" False

echo '# mine' >> "$I/install.sh"          # a change of yours, in a file the release doesn't touch
release 9.7.0 k3 new-in-97
touch "$TMP/cut-checkout"
PATH=$TMP/gitwrap:$PATH update "$I"; st=$?
expect "killed mid-checkout: half moved (the new VERSION, the old HEAD)" "$st $(at "$I")" "137 9.7.0 v9.6.0"
expect "--status: unfinished" "$(status_field unfinished)" True
update "$I"; st=$?
expect "the next run finishes the move" "$st $(at "$I") $(cat "$I/new-in-97")" "0 9.7.0 v9.7.0 9.7.0"
expect "only your own change is left, and kept" "$(git -C "$I" status --porcelain | sed "s/^ *//" | flat) $(tail -n 1 "$I/install.sh")" "M install.sh # mine"
expect "--status: finished" "$(status_field unfinished)" False
git -C "$I" checkout -q -- install.sh

F2=$TMP/fresh-cut
mkdir -p "$F2" && git -C "$I" archive v9.7.0 | tar -C "$F2" -xf -
git -C "$F2" init -q && git -C "$F2" remote add origin "$TMP/origin.git"   # a first run cut off after git init
update "$F2"; st=$?
expect "a copy whose first run was cut off still becomes a checkout of its release" "$st $(at "$F2") $(git -C "$F2" status --porcelain | wc -l | tr -d ' ')" "0 9.7.0 v9.7.0 0"

echo "== --follow main"
git -C "$W" commit -q --allow-empty -m "work after 9.5.0" && git -C "$W" push -q origin main
ARCHELON_DIR=$I "$I/system/usr/local/bin/archelon-update" --follow main >/dev/null
expect "remembered" "$(cat "$XDG_STATE_HOME/archelon/follow")" main
update "$I"
expect "back on main, at its tip" "$(git -C "$I" symbolic-ref -q --short HEAD) $(git -C "$I" log -1 --format=%s)" "main work after 9.5.0"
ARCHELON_DIR=$I "$I/system/usr/local/bin/archelon-update" --follow releases >/dev/null
expect "and back to releases" "$(cat "$XDG_STATE_HOME/archelon/follow")" releases

echo "== Hyprland waits for a release tested with it (lib/hyprland.sh)"
# A fake pacman: Hyprland OFFERED in the repos, INSTALLED here; every call logged.
mkdir -p "$TMP/pacbin"
cat > "$TMP/pacbin/pacman" <<'SH'
#!/bin/sh
echo "$*" >> "$PACLOG"
case $1 in
  -Q) [ "$2" = hyprland ] && echo "hyprland $INSTALLED" ;;
  -Qq) printf '%s\n' hyprland hyprutils aquamarine hyprlang xdg-desktop-portal-hyprland firefox ;;
  -Si) echo "Version         : $OFFERED" ;;
  -Su) [ -n "${FAIL_HELD:-}" ] && case " $* " in *" --ignore "*) exit 1 ;; esac ;;
esac
exit 0
SH
chmod +x "$TMP/pacbin/pacman"
gate() {   # gate OFFERED [env...]: run the upgrade step, print the pacman calls
  : > "$TMP/paclog"
  env PATH="$TMP/pacbin:$PATH" PACLOG="$TMP/paclog" INSTALLED=0.57.2-1 OFFERED="$1" "${@:2}" ARCHELON_DIR="$I" \
    "$I/system/usr/local/bin/archelon-update" --no-pull </dev/null >"$TMP/gate-out" 2>&1
  grep -E '^-S[yu]' "$TMP/paclog" | flat
}
expect "a tested Hyprland comes in with the rest" "$(gate 1:0.57.2-3)" "-Sy -Su --noconfirm"
expect "an untested one waits, with its libraries" "$(gate 0.58.0-1)" \
  "-Sy -Su --ignore hyprland,hyprutils,aquamarine,hyprlang,xdg-desktop-portal-hyprland --noconfirm"
expect "  and says so" "$(grep -c "Hyprland 0.58.0 isn't tested" "$TMP/gate-out")" 1
expect "the same version: nothing held" "$(gate 0.57.2-1)" "-Sy -Su --noconfirm"
expect "held but blocking the rest: everything goes" "$(gate 0.58.0-1 FAIL_HELD=1)" \
  "-Sy -Su --ignore hyprland,hyprutils,aquamarine,hyprlang,xdg-desktop-portal-hyprland --noconfirm -Su --noconfirm"
(
  # shellcheck source=lib/hyprland.sh
  HYPRLAND_TESTED=$TMP/tested; source "$SRC/lib/hyprland.sh"
  printf '# comment\n0.57.2\n0.58.*   # a series\n' > "$TMP/tested"
  r=""; for v in 0.57.2-1 1:0.58.3-2 0.57.3-1 0.59.0-1; do hyprland_is_tested "$v" && r+="$v=yes " || r+="$v=no "; done
  expect "versions, epochs, globs" "$r" "0.57.2-1=yes 1:0.58.3-2=yes 0.57.3-1=no 0.59.0-1=no "
  HYPRLAND_TESTED=$TMP/none
  hyprland_is_tested 9.9.9 && r=yes || r=no
  expect "no list (an older release): anything goes" "$r" yes
  ((FAILS == 0))
) || FAILS=$((FAILS + 1))

echo
if ((FAILS)); then echo "$FAILS of $COUNT failed"; exit 1; fi
echo "all $COUNT passed"
