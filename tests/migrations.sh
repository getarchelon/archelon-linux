#!/usr/bin/env bash
# archelon-update and its migrations, in a throwaway home: order, records, failures,
# fresh installs, --dry-run, and each real migration on old and edited configs.
# Nothing outside a temp folder is touched; root steps go to a fake sudo.
# Run: tests/migrations.sh
# shellcheck disable=SC2016,SC2012,SC2010,SC2153,SC2030,SC2031  # migration bodies are literal; names are plain; each test sets its env in a subshell on purpose
set -uo pipefail
ARCHELON_ROOT=$(cd "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
export ARCHELON_ROOT DRY_RUN=0 HOME=$TMP/home XDG_CONFIG_HOME=$TMP/home/.config \
  XDG_STATE_HOME=$TMP/home/.local/state XDG_CACHE_HOME=$TMP/home/.cache ARCHELON_LOG=$TMP/log
unset HYPRLAND_INSTANCE_SIGNATURE ARCHELON_DIR   # never reload the real desktop
unset COMMANDSLATE_DATA_DIR                      # ...nor write into a running CommandSlate's data
# ...nor reach the real session's systemd (shell restarts, timers).
unset DBUS_SESSION_BUS_ADDRESS
export XDG_RUNTIME_DIR=$TMP/run
mkdir -p "$HOME"
# shellcheck source=/dev/null
source "$ARCHELON_ROOT/lib/common.sh"
trap - ERR
trap 'rm -rf "$TMP"' EXIT

# Root steps: commands on /usr are only logged, the rest (system markers in $TMP) run.
mkdir -p "$TMP/bin"
cat > "$TMP/bin/fake-sudo" <<EOF
#!/bin/sh
echo "\$*" >> "$TMP/root.log"
case " \$* " in *" /usr/"*|*" /etc/"*) exit 0 ;; esac
exec "\$@"
EOF
chmod +x "$TMP/bin/fake-sudo"
export ARCHELON_SUDO=$TMP/bin/fake-sudo ARCHELON_OS_RELEASE=$TMP/os-release ARCHELON_SELF=$TMP/usr-local-bin/archelon-update
# No snapshots of the machine running the tests (its snapper would take them).
export ARCHELON_SNAPPER_CONFIG=$TMP/no-snapper-config
# Archelon Shell is built into the temp folder (on an Archelon machine, archelon-update
# rebuilds it), from fonts already "cached" so nothing is downloaded.
export ARCHELON_SHELL_DEST=$TMP/shell-dest
FONTS=$(sed -n 's/^FONTS_SHA=//p' "$ARCHELON_ROOT/shell/build.sh")
mkdir -p "$XDG_CACHE_HOME/archelon/shell-fonts-$FONTS" && touch "$XDG_CACHE_HOME/archelon/shell-fonts-$FONTS/.complete"
VERSION=$(<"$ARCHELON_ROOT/VERSION")

FAILS=0 COUNT=0
expect() {   # expect LABEL GOT WANT
  COUNT=$((COUNT + 1))
  if [[ $2 == "$3" ]]; then printf '  ok    %s\n' "$1"
  else printf '  FAIL  %s\n        got:  %s\n        want: %s\n' "$1" "$2" "$3"; FAILS=$((FAILS + 1)); fi
}
migrate() { run_migration "$W" >>"$TMP/out2" 2>&1; }
flat() { tr '\n' ' ' | sed 's/ $//'; }

# A fresh set of state folders and made-up migrations.
fixture() {
  export MIGRATIONS_DIR=$TMP/$1/migrations MIGRATION_STATE=$TMP/$1/user MIGRATION_SYSTEM_STATE=$TMP/$1/system
  RAN=$TMP/$1/ran
  mkdir -p "$MIGRATIONS_DIR"
  mig 1700000300-c 'echo c >> "$RAN"'
  mig 1700000100-a 'echo a >> "$RAN"'
  mig 900000000-early 'echo early >> "$RAN"'
  mig 1700000200-b '# scope: system' 'echo b >> "$RAN"'
  export RAN
}
mig() { local n=$1; shift; printf '%s\n' "# shellcheck shell=bash" "$@" > "$MIGRATIONS_DIR/$n.sh"; }
update() { "$ARCHELON_ROOT/system/usr/local/bin/archelon-update" --no-pull --no-upgrade "$@" </dev/null >"$TMP/out" 2>&1; }

# shellcheck source=/dev/null
source "$ARCHELON_ROOT/lib/migrations.sh"

echo "== order and records"
fixture one
# shellcheck source=/dev/null
source "$ARCHELON_ROOT/lib/migrations.sh"
expect "sorted by number, not text" "$(migration_list | flat)" "900000000-early 1700000100-a 1700000200-b 1700000300-c"
expect "scope from '# scope: system'" "$(migration_scope 1700000200-b) $(migration_scope 1700000100-a)" "system user"
update --dry-run; st=$?
expect "--dry-run exits 0" "$st" 0
expect "--dry-run lists all four" "$(grep -c 'would run' "$TMP/out")" 4
expect "--dry-run runs and records nothing" "$(cat "$RAN" 2>/dev/null; ls "$MIGRATION_STATE" "$MIGRATION_SYSTEM_STATE" 2>/dev/null)" ""
update; st=$?
expect "update exits 0" "$st" 0
expect "ran once each, oldest first" "$(flat < "$RAN")" "early a b c"
expect "user ones recorded per user" "$(ls "$MIGRATION_STATE" | flat)" "1700000100-a 1700000300-c 900000000-early"
expect "system one recorded per machine" "$(ls "$MIGRATION_SYSTEM_STATE")" "1700000200-b"
expect "installs itself to /usr/local/bin" "$(grep -c "install -Dm755 .* $TMP/usr-local-bin/archelon-update" "$TMP/root.log")" 1
expect "os-release gets the version" "$(grep -c "^VERSION=\"$VERSION\"$" "$ARCHELON_OS_RELEASE") $(grep -cx /usr/local/lib/archelon/apply-os-release "$TMP/root.log")" "1 1"
expect "says the version and commit" "$(grep -cE "Archelon v$VERSION \(([0-9a-f]{7,}|no git history)\) is up to date" "$TMP/out")" 1
: > "$TMP/root.log"
update; st=$?
expect "same version: os-release left alone" "$(grep -cx /usr/local/lib/archelon/apply-os-release "$TMP/root.log")" 0
expect "second run: nothing runs again" "$st $(flat < "$RAN")" "0 early a b c"
expect "second run says none" "$(grep -c 'none to run' "$TMP/out")" 1

sed -i 's/^VERSION=.*/VERSION="0.0.1"/' "$ARCHELON_OS_RELEASE"
update --dry-run
expect "--dry-run: would set the new version" "$(grep -c "would set os-release to Archelon $VERSION (now: 0.0.1)" "$TMP/out")" 1
update
expect "new version: os-release updated" "$(grep -c "^VERSION=\"$VERSION\"$" "$ARCHELON_OS_RELEASE")" 1

echo "== --status and --auto"
# A fake systemctl: records calls; a timer counts as enabled while its unit file exists.
printf '#!/bin/sh\necho "$*" >> "%s/systemctl.log"\ncase "$*" in *is-enabled*) [ -f "%s/systemd/user/archelon-update.timer" ] ;; esac\n' \
  "$TMP" "$XDG_CONFIG_HOME" > "$TMP/bin/systemctl"
chmod +x "$TMP/bin/systemctl"
upd() { PATH=$TMP/bin:$PATH "$ARCHELON_ROOT/system/usr/local/bin/archelon-update" "$@" </dev/null; }
field() { python3 -c "import json,sys; print(json.loads(sys.argv[1])[sys.argv[2]])" "$1" "$2"; }
json=$(upd --status)
expect "--status is JSON with the repo's version" "$(field "$json" version)" "$VERSION"
expect "--status: pending fixes counted" "$(field "$json" pending)" "$(migration_pending | wc -l)"
sed -i 's/^VERSION=.*/VERSION="0.0.1"/' "$ARCHELON_OS_RELEASE"
json=$(upd --status)
expect "--status: an old os-release means an update is needed" "$(field "$json" system) $(field "$json" needed)" "0.0.1 True"
expect "--status: not automatic yet" "$(field "$json" auto)" "False"
upd --auto on >/dev/null
expect "--auto on: an hourly timer, enabled" \
  "$(grep -c '^OnUnitActiveSec=1h$' "$XDG_CONFIG_HOME/systemd/user/archelon-update.timer") $(grep -c 'enable --now archelon-update.timer' "$TMP/systemctl.log")" "1 1"
expect "--auto on: runs the updater without pacman, quietly" \
  "$(grep -c -- '--no-upgrade --background$' "$XDG_CONFIG_HOME/systemd/user/archelon-update.service")" 1
expect "--status: automatic now" "$(field "$(upd --status)" auto)" "True"
upd --auto off >/dev/null
expect "--auto off: timer gone" "$([[ -e $XDG_CONFIG_HOME/systemd/user/archelon-update.timer ]] && echo left || echo gone) $(field "$(upd --status)" auto)" "gone False"
sed -i "s/^VERSION=.*/VERSION=\"$VERSION\"/" "$ARCHELON_OS_RELEASE"

echo "== one update at a time"
LOCK=$XDG_STATE_HOME/archelon/update.pid
expect "lock removed after a run" "$([[ -e $LOCK ]] && echo left || echo gone)" gone
bash -c 'exec -a archelon-update sleep 30' & other=$!
echo "$other" > "$LOCK"; update; st=$?
expect "a running update blocks another" "$st $(grep -c 'another archelon-update is running' "$TMP/out")" "1 1"
kill "$other" 2>/dev/null; wait "$other" 2>/dev/null
sleep 0 & dead=$!; wait "$dead"; echo "$dead" > "$LOCK"; update; st=$?
expect "a stale lock doesn't" "$st" 0
# After a restart the number in a lock left by a killed run can belong to anything else.
sleep 30 & other=$!
echo "$other" > "$LOCK"; update; st=$?
expect "a lock naming a live process that isn't archelon-update doesn't" "$st" 0
kill "$other" 2>/dev/null; wait "$other" 2>/dev/null
rm -f "$LOCK"

echo "== a failing migration stops the update"
fixture two
mig 1700000250-broken 'echo broken >> "$RAN"' 'false' 'echo never >> "$RAN"'
update; st=$?
expect "update fails" "$st" 1
expect "stops at the failure" "$(flat < "$RAN")" "early a b broken"
expect "failed one isn't recorded" "$(migration_done 1700000250-broken && echo yes || echo no)" no
expect "the ones after it aren't run" "$(migration_done 1700000300-c && echo yes || echo no)" no
expect "says which one failed" "$(grep -c 'migration 1700000250-broken failed' "$TMP/out")" 1
mig 1700000250-broken 'echo fixed >> "$RAN"'
update; st=$?
expect "after the fix, the rest run" "$st $(flat < "$RAN")" "0 early a b broken fixed c"

echo "== fresh install"
fixture three
# shellcheck source=/dev/null
source "$ARCHELON_ROOT/steps/80-updates.sh"
init_updates >>"$TMP/out2" 2>&1
expect "every migration marked done" "$(migration_pending | wc -l)" 0
expect "none ran" "$(cat "$RAN" 2>/dev/null)" ""
expect "repo recorded" "$(cat "$XDG_STATE_HOME/archelon/repo")" "$ARCHELON_ROOT"
update --dry-run
expect "then --dry-run has none to run" "$(grep -c 'none to run' "$TMP/out")" 1
mig 1800000000-new 'echo new >> "$RAN"'
update
expect "a later migration still runs" "$(flat < "$RAN")" "new"

echo "== repo migrations"
export MIGRATIONS_DIR=$ARCHELON_ROOT/migrations
for f in "$MIGRATIONS_DIR"/*.sh; do
  n=${f##*/}
  expect "$n: named <unix time>-<name>.sh" "$([[ $n =~ ^[0-9]{10}-[a-z0-9-]+\.sh$ ]] && echo yes)" yes
  expect "$n: parses" "$(bash -n "$f" 2>&1)" ""
done

echo "== 1795990000-workspace-wraparound"
W=1795990000-workspace-wraparound
CONF=$XDG_CONFIG_HOME/hypr
LOOK=$CONF/user/look.lua
NEW=$ARCHELON_ROOT/config/hypr/user/look.lua
OLD_LINE='  animations = { enabled = true, workspace_wraparound = true },  -- wrapping last->first slides the right way'
NEW_LINE='  animations = { enabled = true, workspace_wraparound = false },  -- the row never wraps; wraparound made desktop->1 slide the wrong way'
expect "repo look.lua has the new line" "$(grep -cxF -- "$NEW_LINE" "$NEW")" 1
reset_conf() { rm -rf "$CONF" "$HOME/.config/archelon-backup"; mkdir -p "$CONF/user"; }
# The repo's binds.lua without the capture toolbar's key (1796165560 adds it).
no_capture_key() {
  python3 -c '
import sys
s = open(sys.argv[1]).read()
i = s.index("-- Alt + Shift + 5: the capture toolbar")
j = s.index("\n", s.index("bind(\"ALT + SHIFT + 5\"", i)) + 1
sys.stdout.write(s[:i] + s[j:])' "$ARCHELON_ROOT/config/hypr/user/binds.lua"
}
# Without the Classic desktop's keys (1796166421 adds them).
no_classic_keys() { python3 -c '
import re, sys
s = re.sub(r"-- Classic desktop \(user/classic\.lua\).*?\nbind\(M\(\"H\"\).*?\n", "", sys.stdin.read(), flags=re.S)
s = s.replace(" (Classic: snap, user/classic.lua)", "")
s = s.replace("function() classic.arrow(dir) end,     \"Swap window \" .. dir .. \" (Classic desktop: snap)\")", "hl.dsp.window.swap({ direction = dir }), \"Swap window \" .. dir)")
sys.stdout.write(s)'; }
# Without Alt + Tab's switcher and click to focus (1796177509 adds them).
no_switcher_keys() { python3 -c '
import re, sys
sys.stdout.write(re.sub(r"-- Alt \+ Tab: the most recent window.*?\nbind\(\"ALT \+ F4\".*?\n",
  "bind(\"ALT + Tab\", function()\n  hl.dispatch(hl.dsp.window.cycle_next())\n  hl.dispatch(hl.dsp.window.bring_to_top())\nend, \"Cycle windows\")\n", sys.stdin.read(), flags=re.S))'; }
# The repo's binds.lua as it was before Beacon's binds used its name (1796253919-beacon-binds).
old_beacon_binds() { sed 's/shell("beacon toggle"),               /shell("archelonSpotlight toggle"),     /'; }
hover_focus() { sed 's/^    follow_mouse = 2,.*$/    follow_mouse = 1,   -- focus follows the pointer/'; }
old_look() { awk -v old="$OLD_LINE" -v new="$NEW_LINE" '$0 == new { print old; next } { print }' "$NEW" > "$LOOK"; }

reset_conf; old_look
migrate
expect "old copy: done" "$MIGRATION_STATUS" 0
expect "old copy: now the same as the repo's" "$(cmp -s "$LOOK" "$NEW" && echo same)" same
expect "old copy: backed up" "$(grep -cxF -- "$OLD_LINE" "$HOME"/.config/archelon-backup/*/hypr/user/look.lua)" 1
sleep 1; migrate
expect "second run: no change, no new backup" "$MIGRATION_STATUS $(cmp -s "$LOOK" "$NEW" && echo same) $(ls "$HOME/.config/archelon-backup" | wc -l)" "0 same 1"

reset_conf
printf 'hl.config({\n  animations = { enabled = false, workspace_wraparound=true },\n})\n' > "$LOOK"
migrate
expect "edited line: only true -> false" "$MIGRATION_STATUS $(sed -n 2p "$LOOK")" "0   animations = { enabled = false, workspace_wraparound=false },"

reset_conf
printf -- '-- workspace_wraparound = true\n' > "$LOOK"
migrate
expect "commented-out line: left alone" "$MIGRATION_STATUS $(cat "$LOOK")" "0 -- workspace_wraparound = true"

reset_conf; rm -rf "$CONF/user"; mkdir -p "$TMP/checkout"
awk -v old="$OLD_LINE" -v new="$NEW_LINE" '$0 == new { print old; next } { print }' "$NEW" > "$TMP/checkout/look.lua"
mkdir -p "$CONF/user"; ln -s "$TMP/checkout/look.lua" "$LOOK"
migrate
expect "link into a checkout: left alone" "$MIGRATION_STATUS $(grep -cxF -- "$OLD_LINE" "$TMP/checkout/look.lua")" "0 1"

reset_conf; rm -rf "$CONF/user"
migrate
expect "no look.lua: nothing to do" "$MIGRATION_STATUS" 0

# Hyprland's check: a fake check.sh that rejects wraparound = false when told to.
fake_hypr() {   # fake_hypr ok|reject|broken
  reset_conf; old_look
  : > "$CONF/hyprland.lua"
  printf '#!/bin/sh\necho "$*" >> "%s/check.log"\n' "$TMP" > "$CONF/check.sh"
  case $1 in
    reject) printf 'grep -q "wraparound = false" "%s" && exit 1\nexit 0\n' "$LOOK" >> "$CONF/check.sh" ;;
    broken) echo 'exit 1' >> "$CONF/check.sh" ;;
  esac
  chmod +x "$CONF/check.sh"
  printf '#!/bin/sh\n' > "$TMP/bin/Hyprland"; chmod +x "$TMP/bin/Hyprland"
  rm -f "$TMP/check.log"
}
PATH=$TMP/bin:$PATH

fake_hypr ok; migrate
expect "valid config: checked, then reloaded" "$MIGRATION_STATUS $(flat < "$TMP/check.log")" "0  --reload"
fake_hypr reject; migrate
expect "rejected: fails, old file put back" "$MIGRATION_STATUS $(grep -cxF -- "$OLD_LINE" "$LOOK")" "1 1"
fake_hypr broken; migrate
expect "already broken before: applies, doesn't fail" "$MIGRATION_STATUS $(cmp -s "$LOOK" "$NEW" && echo same)" "0 same"

echo "== 1795993985-update-launcher-entry"
E=1795993985-update-launcher-entry
export ARCHELON_APPLICATIONS=$TMP/applications
: > "$TMP/root.log"
expect "is a system migration" "$(migration_scope $E)" system
run_migration $E >>"$TMP/out2" 2>&1
expect "installs the entry as root" "$MIGRATION_STATUS $(grep -c "install -Dm644 .*/archelon-update.desktop $TMP/applications/archelon-update.desktop" "$TMP/root.log")" "0 1"
mkdir -p "$ARCHELON_APPLICATIONS"; cp "$ARCHELON_ROOT/system/usr/local/share/applications/archelon-update.desktop" "$ARCHELON_APPLICATIONS/"
: > "$TMP/root.log"; run_migration $E >>"$TMP/out2" 2>&1
expect "already there: no root call" "$MIGRATION_STATUS $(wc -l < "$TMP/root.log")" "0 0"
expect "entry runs archelon-update in a terminal" \
  "$(grep -c '^Exec=archelon-terminal .*-- /usr/local/bin/archelon-update$' "$ARCHELON_ROOT/system/usr/local/share/applications/archelon-update.desktop")" 1
if has_cmd desktop-file-validate; then
  expect "entry passes desktop-file-validate" "$(desktop-file-validate "$ARCHELON_ROOT/system/usr/local/share/applications/archelon-update.desktop" 2>&1)" ""
fi

echo "== 1796001789-bar-without-border"
B=1796001789-bar-without-border
DMS=$XDG_CONFIG_HOME/dms
bars() { python3 -c "import json,sys; print(' '.join(str(b.get('borderEnabled')) for b in json.load(open(sys.argv[1]))['barConfigs']))" "$DMS/settings.json"; }
mkdir -p "$DMS"
printf '%s' '{"fontFamily":"Inter","barConfigs":[{"id":"default","borderEnabled":true,"borderColor":"primary","borderThickness":1,"borderOpacity":0.7},{"id":"mine","borderEnabled":true,"borderColor":"secondary","borderThickness":2,"borderOpacity":1}]}' > "$DMS/settings.json"
run_migration "$B" >>"$TMP/out2" 2>&1
expect "stock bar border removed, your own kept" "$MIGRATION_STATUS $(bars)" "0 False True"
expect "other settings untouched" "$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['fontFamily'])" "$DMS/settings.json")" "Inter"
run_migration "$B" >>"$TMP/out2" 2>&1
expect "second run: no change" "$MIGRATION_STATUS $(bars)" "0 False True"
rm -f "$DMS/settings.json"
run_migration "$B" >>"$TMP/out2" 2>&1
expect "no shell settings yet: nothing to do" "$MIGRATION_STATUS" 0

echo "== 1796005999-ghostty-keeps-its-name"
G=1796005999-ghostty-keeps-its-name
printf '#!/bin/sh\necho "$*" >> "%s/root.log"\n' "$TMP" > "$TMP/bin/log-sudo"; chmod +x "$TMP/bin/log-sudo"
expect "is a system migration" "$(migration_scope $G)" system
expect "the launcher leaves Ghostty alone (no rename line)" "$(grep -c '^com.mitchellh.ghostty.desktop|' "$ARCHELON_ROOT/system/usr/local/lib/archelon/tidy-launcher")" 0
: > "$TMP/root.log"
( export ARCHELON_SUDO=$TMP/bin/log-sudo ARCHELON_TIDY=$TMP/tidy-launcher; run_migration $G >>"$TMP/out2" 2>&1; echo "$MIGRATION_STATUS" > "$TMP/st" )
expect "installs the new tidy-up, then runs it" "$(cat "$TMP/st") $(grep -c "install -Dm755 .* $TMP/tidy-launcher" "$TMP/root.log") $(grep -cx "$TMP/tidy-launcher" "$TMP/root.log")" "0 1 1"
: > "$TMP/root.log"; ln -sf "$ARCHELON_ROOT/system/usr/local/lib/archelon/tidy-launcher" "$TMP/tidy-link"
( export ARCHELON_SUDO=$TMP/bin/log-sudo ARCHELON_TIDY=$TMP/tidy-link; run_migration $G >>"$TMP/out2" 2>&1 )
expect "a link into a checkout: just runs it" "$(grep -c install "$TMP/root.log") $(grep -cx "$TMP/tidy-link" "$TMP/root.log")" "0 1"

echo "== 1796007975-windows-open-right"
R=1796007975-windows-open-right
mkdir -p "$TMP/wr/hypr/user"
printf 'x({\n  dwindle = { preserve_split = true },\n})\n' > "$TMP/wr/hypr/user/look.lua"
( export XDG_CONFIG_HOME=$TMP/wr HOME=$TMP/wrhome; run_migration $R >>"$TMP/out2" 2>&1 )
expect "shipped line: force_split = 2 added" "$(grep -c 'preserve_split = true, force_split = 2 }' "$TMP/wr/hypr/user/look.lua")" 1
cp "$TMP/wr/hypr/user/look.lua" "$TMP/wr/once"
( export XDG_CONFIG_HOME=$TMP/wr HOME=$TMP/wrhome; run_migration $R >>"$TMP/out2" 2>&1 )
expect "second run: no change" "$(cmp -s "$TMP/wr/once" "$TMP/wr/hypr/user/look.lua" && echo same)" same
printf '  dwindle = { preserve_split = false },\n' > "$TMP/wr/hypr/user/look.lua"
( export XDG_CONFIG_HOME=$TMP/wr HOME=$TMP/wrhome; run_migration $R >>"$TMP/out2" 2>&1 )
expect "a line you changed: left alone" "$(cat "$TMP/wr/hypr/user/look.lua")" "  dwindle = { preserve_split = false },"
expect "repo look.lua has it" "$(grep -c 'force_split = 2' "$ARCHELON_ROOT/config/hypr/user/look.lua")" 1

echo "== 1796008944-apps-keep-their-own-names"
A=1796008944-apps-keep-their-own-names
mkdir -p "$TMP/icons" && touch "$TMP/icons/archelon-files.svg" "$TMP/icons/archelon-email.svg" "$TMP/icons/archelon-shell.svg"
: > "$TMP/root.log"
( export ARCHELON_SUDO=$TMP/bin/log-sudo ARCHELON_TIDY=$TMP/tidy-launcher ARCHELON_ICONS=$TMP/icons; run_migration $A >>"$TMP/out2" 2>&1; echo "$MIGRATION_STATUS" > "$TMP/st" )
expect "is a system migration" "$(migration_scope $A)" system
expect "runs the new tidy-up" "$(cat "$TMP/st") $(grep -cx "$TMP/tidy-launcher" "$TMP/root.log")" "0 1"
expect "removes the unused icons, keeps the shell's" "$(grep '^rm ' "$TMP/root.log" | grep -c 'archelon-files.svg.*archelon-email.svg\|archelon-email.svg.*archelon-files.svg') $(grep -c 'archelon-shell' "$TMP/root.log")" "1 0"
expect "no app is renamed (the shell's own entries are shipped as they are)" "$(sed -n '/^RENAME=\"/,/^\"/p' "$ARCHELON_ROOT/system/usr/local/lib/archelon/tidy-launcher" | grep -c '|')" 0

echo "== 1795980000-renamed-to-archelon-system"
S=1795980000-renamed-to-archelon-system
SR=$TMP/sysroot
mk() { mkdir -p "$(dirname "$SR$1")"; printf '%s\n' "${2:-x}" > "$SR$1"; }
mk /usr/local/bin/archy47-update 'old updater: archy47'
mk /usr/local/bin/archy47-theme
mk /usr/local/share/applications/archy47-update.desktop 'Exec=archy47-update'
mk /usr/share/icons/hicolor/scalable/apps/archy47.svg '<svg><title>Archy47</title></svg>'
mk /usr/share/archy47/AGENTS.md 'This machine runs **Archy47**'
mk /usr/share/archy47/shell/shell.qml 'Archy47 Shell'
mk /usr/share/archy47/os-release 'NAME="Archy47"'
mk /usr/local/lib/archy47/tidy-launcher
mk /usr/share/backgrounds/archy47/archy47-crimson.png
mk /usr/share/backgrounds/archy47/archy47-contract.png
mk /usr/share/plymouth/themes/archy47/archy47.plymouth 'ImageDir=/usr/share/plymouth/themes/archy47'
mk /var/lib/archy47/migrations/1796009282-minimal-dock
mk /etc/pacman.d/hooks/archy47-os-release.hook 'Exec = /usr/local/lib/archy47/apply-os-release'
mk /etc/systemd/user/dms.service.d/archy47.conf 'Description=Archy47 Shell'
mk /etc/udev/rules.d/61-archy47-gpu.rules 'SYMLINK+="dri/archy47-igpu"'
mk /etc/greetd/config.toml "command = \"tuigreet --greeting 'Archy47' --cmd /usr/local/bin/hypr-session\""
mk /etc/greetd/config.toml.pre-archy47 'original'
mk /etc/plymouth/plymouthd.conf 'Theme=archy47'
mk /etc/hostname archy47
mk /etc/hosts '127.0.1.1 archy47.localdomain archy47'
( export ARCHELON_SYSROOT=$SR; run_migration $S >>"$TMP/out2" 2>&1; echo "$MIGRATION_STATUS" > "$TMP/st" )
expect "is a system migration, numbered before the rest" "$(migration_scope $S) $(migration_list | head -2 | flat)" "system $S 1795980001-renamed-to-archelon"
expect "exits 0" "$(cat "$TMP/st")" 0
expect "the root script has no stray quote in it" "$(sed -n "/^ROOT_SH=/,/^exit 0'$/p" "migrations/$S.sh" | sed '1d;$d' | grep -c "'")" 0
expect "nothing named archy47 is left but the updater link" "$(cd "$SR" && find . -name '*archy47*' | sort | flat)" "./usr/local/bin/archy47-update"
expect "archy47-update now runs archelon-update" "$(readlink "$SR/usr/local/bin/archy47-update")" archelon-update
expect "commands come from the repo" "$(cmp -s "$SR/usr/local/bin/archelon-update" system/usr/local/bin/archelon-update && echo same) $(test -x "$SR/usr/local/bin/archelon-theme" && echo x)" "same x"
expect "done migrations moved with /var/lib" "$(ls "$SR/var/lib/archelon/migrations")" 1796009282-minimal-dock
expect "os-release says Archelon and the version" "$(grep -c "^NAME=\"Archelon\"$" "$SR/usr/share/archelon/os-release") $(grep -c "^VERSION=\"$VERSION\"$" "$SR/usr/share/archelon/os-release")" "1 1"
expect "the built shell is moved, not edited (it's rebuilt)" "$(cat "$SR/usr/share/archelon/shell/shell.qml")" "Archy47 Shell"
expect "renamed inside: hook, drop-in, udev, splash" "$(cat "$SR/etc/pacman.d/hooks/archelon-os-release.hook" "$SR/etc/systemd/user/dms.service.d/archelon.conf" "$SR/etc/udev/rules.d/61-archelon-gpu.rules" | grep -c rchy47) $(grep -c 'dri/archelon-igpu' "$SR/etc/udev/rules.d/61-archelon-gpu.rules")" "0 1"
expect "splash theme" "$(cat "$SR/etc/plymouth/plymouthd.conf") $(ls "$SR/usr/share/plymouth/themes/archelon" | grep -c archelon.plymouth)" "Theme=archelon 1"
expect "login greeting" "$(grep -c "greeting 'Archelon'" "$SR/etc/greetd/config.toml")" 1
expect "backups keep their original, under the new suffix" "$(cat "$SR/etc/greetd/config.toml.pre-archelon")" original
expect "hostname (it was the distro's name)" "$(cat "$SR/etc/hostname") $(cat "$SR/etc/hosts")" "archelon 127.0.1.1 archelon.localdomain archelon"
expect "wallpapers renamed; contract and signal replaced" "$(ls "$SR/usr/share/backgrounds/archelon" | grep -c 'archelon-crimson\|archelon-carapace\|archelon-tide') $(ls "$SR/usr/share/backgrounds/archelon" | grep -c 'contract\|signal')" "3 0"
( export ARCHELON_SYSROOT=$SR; run_migration $S >>"$TMP/out2" 2>&1; echo "$MIGRATION_STATUS" > "$TMP/st" )
expect "second run: nothing to do" "$(cat "$TMP/st") $(cd "$SR" && find . -name '*archy47*' | flat)" "0 ./usr/local/bin/archy47-update"
mkdir -p "$TMP/fresh"
( export ARCHELON_SYSROOT=$TMP/fresh; run_migration $S >>"$TMP/out2" 2>&1; echo "$MIGRATION_STATUS" > "$TMP/st" )
expect "fresh install: nothing to do" "$(cat "$TMP/st") $(find "$TMP/fresh" -mindepth 1 | wc -l)" "0 0"
SR=$TMP/devroot
mk /usr/local/bin/archy47-theme
ln -s /nowhere "$SR/usr/local/bin/archy47-agent"
mk /etc/distro-dev-active archy47
( export ARCHELON_SYSROOT=$SR; run_migration $S >>"$TMP/out2" 2>&1 )
expect "distro-dev: links dropped, nothing copied from the repo" "$(ls "$SR/usr/local/bin" | flat) $(cat "$SR/etc/distro-dev-active")" "archelon-theme archelon"
SR=$TMP/mergeroot
mk /usr/share/archy47/shell/shell.qml built
mk /usr/share/archy47/AGENTS.md old
ln -s /nowhere "$SR/usr/share/archy47/logo.svg"
mk /usr/share/archelon/AGENTS.md new
mk /usr/local/bin/archy47-theme
mk /etc/distro-dev-active archelon
( export ARCHELON_SYSROOT=$SR; run_migration $S >>"$TMP/out2" 2>&1 )
expect "both folders: real files merged in, the new ones win, links dropped" "$(cat "$SR/usr/share/archelon/shell/shell.qml" "$SR/usr/share/archelon/AGENTS.md" | flat) $(test -e "$SR/usr/share/archelon/logo.svg" || echo nolink) $(test -e "$SR/usr/share/archy47" || echo gone)" "built new nolink gone"

echo "== 1795980001-renamed-to-archelon"
U=1795980001-renamed-to-archelon
H=$TMP/renhome
mkdir -p "$H/.config/hypr/user" "$H/.config/dms/plugins/AgentsPanel" "$H/.local/state/archy47/migrations" \
  "$H/.config/archy47" "$H/.local/state/DankMaterialShell" "$H/.claude" "$H/.config/systemd/user" "$H/repo/user"
printf 'bind(M("space"), dms("archy47Spotlight toggle"))\n' > "$H/.config/hypr/user/binds.lua"
ln -s "$H/repo/user/look.lua" "$H/.config/hypr/user/look.lua"
printf 'archy47 in the repo\n' > "$H/repo/user/look.lua"
printf '{"bar":["archy47Agents"],"desktopWidgets":[{"id":"archy47Clock"}]}\n' > "$H/.config/dms/settings.json"
printf '{"wallpaperPath":"/usr/share/backgrounds/archy47/archy47-contract.png"}\n' > "$H/.local/state/DankMaterialShell/session.json"
mkdir -p "$H/.local/state/dms/wellbeing"
printf 'BOLT\0\0\x01archy47.agent\0\x02' > "$H/.local/state/dms/wellbeing/db"
cp "$H/.local/state/dms/wellbeing/db" "$TMP/db.orig"
touch "$H/.local/state/archy47/migrations/1796009282-minimal-dock"
echo "$H/.local/share/archy47" > "$H/.local/state/archy47/repo"
echo 3 > "$H/.config/archy47/shell-style"
printf '# mine\n\n<!-- archy47:begin -->\nThis machine runs Archy47.\n<!-- archy47:end -->\n' > "$H/.claude/CLAUDE.md"
printf '[Service]\nExecStart=/usr/local/bin/archy47-update --background\n' > "$H/.config/systemd/user/archy47-update.service"
printf '[Timer]\nOnUnitActiveSec=1h\n' > "$H/.config/systemd/user/archy47-update.timer"
( export HOME=$H XDG_CONFIG_HOME=$H/.config XDG_STATE_HOME=$H/.local/state XDG_DATA_HOME=$H/.local/share XDG_CACHE_HOME=$H/.cache ARCHELON_GUIDE=$TMP/no-guide
  run_migration $U >>"$TMP/out2" 2>&1; echo "$MIGRATION_STATUS" > "$TMP/st" )
expect "exits 0" "$(cat "$TMP/st")" 0
expect "state moved, done migrations kept" "$(ls "$H/.local/state/archelon/migrations") $(test -e "$H/.local/state/archy47" || echo gone)" "1796009282-minimal-dock gone"
expect "config folder moved" "$(cat "$H/.config/archelon/shell-style") $(test -e "$H/.config/archy47" || echo gone)" "3 gone"
expect "keybinds and shell settings renamed" "$(cat "$H/.config/hypr/user/binds.lua" "$H/.config/dms/settings.json" | grep -c rchy47) $(grep -c archelonClock "$H/.config/dms/settings.json")" "0 1"
expect "a redrawn wallpaper maps to its new name" "$(grep -o 'backgrounds/[a-z-]*/[a-z-]*.png' "$H/.local/state/DankMaterialShell/session.json")" "backgrounds/archelon/archelon-carapace.png"
expect "binary files (the shell's databases) are never edited" "$(cmp -s "$TMP/db.orig" "$H/.local/state/dms/wellbeing/db" && echo same)" same
expect "files linked into a repo are left alone" "$(cat "$H/repo/user/look.lua")" "archy47 in the repo"
expect "changed files backed up" "$(find "$H/.config/archelon-backup" -name binds.lua | wc -l)" 1
expect "update timer renamed" "$(ls "$H/.config/systemd/user" | flat) $(grep -c archelon-update "$H/.config/systemd/user/archelon-update.service")" "archelon-update.service archelon-update.timer 1"
expect "old guide block dropped, your own lines kept" "$(cat "$H/.claude/CLAUDE.md")" "# mine"
( export HOME=$H XDG_CONFIG_HOME=$H/.config XDG_STATE_HOME=$H/.local/state XDG_DATA_HOME=$H/.local/share XDG_CACHE_HOME=$H/.cache ARCHELON_GUIDE=$TMP/no-guide
  run_migration $U >>"$TMP/out2" 2>&1; echo "$MIGRATION_STATUS" > "$TMP/st" )
expect "second run: no change, no new backup" "$(cat "$TMP/st") $(ls "$H/.config/archelon-backup" | wc -l)" "0 1"

echo "== before the rename: done migrations still count"
( export MIGRATION_STATE=$TMP/new/user MIGRATION_SYSTEM_STATE=$TMP/new/sys \
         MIGRATION_LEGACY_STATE=$TMP/old/user MIGRATION_LEGACY_SYSTEM_STATE=$TMP/old/sys
  mkdir -p "$TMP/old/user" "$TMP/old/sys"
  touch "$TMP/old/user/1796007975-windows-open-right" "$TMP/old/sys/1796008944-apps-keep-their-own-names"
  migration_pending > "$TMP/pend" )
expect "old records count, the rename ones run" "$(grep -c 'windows-open-right\|apps-keep-their-own-names' "$TMP/pend") $(head -2 "$TMP/pend" | flat)" "0 1795980000-renamed-to-archelon-system 1795980001-renamed-to-archelon"
expect "the old updater's handoff exists and runs archelon-update" "$(test -x system/usr/local/bin/archy47-update && grep -c 'exec "$here/archelon-update"' system/usr/local/bin/archy47-update)" 1

echo "== 1796030000-firewall"
F=1796030000-firewall
: > "$TMP/root.log"
mkdir -p "$TMP/nofw" && printf '#!/bin/sh\nexit 3\n' > "$TMP/nofw/systemctl" && chmod +x "$TMP/nofw/systemctl"
( export ARCHELON_SUDO=$TMP/bin/log-sudo PATH=$TMP/nofw:$PATH; run_migration $F >>"$TMP/out2" 2>&1; echo "$MIGRATION_STATUS" > "$TMP/st" )
expect "is a system migration" "$(migration_scope $F)" system
expect "one root call" "$(cat "$TMP/st") $(grep -c '^bash -c set -eu' "$TMP/root.log")" "0 1"
expect "installs ufw if missing, keeps an active one, then turns it on" \
  "$(grep -c 'pacman -S --needed --noconfirm ufw' "$TMP/root.log") $(grep -c 'already on; your rules kept' "$TMP/root.log") $(grep -c 'ufw default deny incoming' "$TMP/root.log") $(grep -c 'systemctl enable --now ufw.service' "$TMP/root.log")" "1 1 1 1"
: > "$TMP/root.log"
( export ARCHELON_SUDO=$TMP/bin/log-sudo; run_migration $F >>"$TMP/out2" 2>&1 )
expect "firewalld running: left alone, no root call" "$(wc -l < "$TMP/root.log")" 0
expect "new installs get it too" "$(grep -c '^ufw ' packages/base.txt) $(grep -c 'setup_firewall$' steps/30-system.sh)" "1 1"

echo "== 1796030100-archpilot-keeps-its-access"
P=1796030100-archpilot-keeps-its-access
AH=$TMP/aphome
mkdir -p "$AH/.config/archpilot" "$AH/.local/share/archpilot"
printf '{"port": 8765}\n' > "$AH/.config/archpilot/config.json"
( export HOME=$AH XDG_CONFIG_HOME=$AH/.config XDG_DATA_HOME=$AH/.local/share; run_migration $P >>"$TMP/out2" 2>&1 )
expect "a machine that used archpilot keeps system access, other settings kept" \
  "$(python3 -c 'import json,sys; c=json.load(open(sys.argv[1])); print(c["access"], c["port"])' "$AH/.config/archpilot/config.json")" "system 8765"
printf '{"access": "sandbox"}\n' > "$AH/.config/archpilot/config.json"
( export HOME=$AH XDG_CONFIG_HOME=$AH/.config XDG_DATA_HOME=$AH/.local/share; run_migration $P >>"$TMP/out2" 2>&1 )
expect "a choice already made is kept" "$(cat "$AH/.config/archpilot/config.json")" '{"access": "sandbox"}'
rm -rf "$AH/.config/archpilot/config.json"
( export HOME=$AH XDG_CONFIG_HOME=$AH/.config XDG_DATA_HOME=$AH/.local/share; run_migration $P >>"$TMP/out2" 2>&1 )
expect "installed but never configured: written down as system" "$(grep -c '"access": "system"' "$AH/.config/archpilot/config.json")" 1
rm -rf "$AH/.config/archpilot" "$AH/.local/share/archpilot"
( export HOME=$AH XDG_CONFIG_HOME=$AH/.config XDG_DATA_HOME=$AH/.local/share; run_migration $P >>"$TMP/out2" 2>&1 )
expect "no archpilot here: nothing written" "$(test -e "$AH/.config/archpilot/config.json" && echo written || echo none)" none

echo "== 1796061500-plugin-shortcuts"
W=1796061500-plugin-shortcuts
MAIN=$CONF/hyprland.lua
reset_conf
grep -v 'user\.plugins' "$ARCHELON_ROOT/config/hypr/hyprland.lua" > "$MAIN"
rm -f "$CONF/check.sh"
migrate
expect "old hyprland.lua: loads user.plugins right after user.binds" \
  "$MIGRATION_STATUS $(grep -A1 -x 'load("user.binds")' "$MAIN" | tail -1)" \
  '0 load("user.plugins", true)   -- plugin shortcuts, written by archelon-plugin'
expect "...the rest as it was" "$(grep -v 'user\.plugins' "$MAIN" | cmp -s - "$ARCHELON_ROOT/config/hypr/hyprland.lua" && echo same || echo changed)" \
  "$(grep -v 'user\.plugins' "$ARCHELON_ROOT/config/hypr/hyprland.lua" | cmp -s - "$ARCHELON_ROOT/config/hypr/hyprland.lua" && echo same || echo changed)"
expect "...a backup" "$(find "$HOME/.config/archelon-backup" -name hyprland.lua | wc -l)" 1
migrate
expect "twice: added once" "$(grep -c 'user\.plugins' "$MAIN")" 1
cp "$ARCHELON_ROOT/config/hypr/hyprland.lua" "$MAIN"; migrate
expect "new hyprland.lua: left as it is" "$(cmp -s "$MAIN" "$ARCHELON_ROOT/config/hypr/hyprland.lua" && echo same)" same
printf '#!/bin/sh\necho "$*" >> "%s/check.log"\ngrep -q user.plugins "%s" && exit 1\nexit 0\n' "$TMP" "$MAIN" > "$CONF/check.sh"
chmod +x "$CONF/check.sh"
grep -v 'user\.plugins' "$ARCHELON_ROOT/config/hypr/hyprland.lua" > "$MAIN"; migrate
expect "Hyprland rejects it: fails, old file put back" "$MIGRATION_STATUS $(grep -c 'user\.plugins' "$MAIN")" "1 0"

echo "== 1796063662-no-dms-plugins"
N=1796063662-no-dms-plugins
NH=$TMP/nphome
nomig() { ( export HOME=$NH XDG_CONFIG_HOME=$NH/.config; run_migration $N >>"$TMP/out2" 2>&1; echo "$MIGRATION_STATUS" > "$TMP/st" ); }
pset() { python3 -c 'import json,sys; print(" ".join(sorted(json.load(open(sys.argv[1])))))' "$NH/.config/dms/plugin_settings.json"; }
mkdir -p "$NH/.config/dms/plugins/AgentsPanel"
printf '{"id":"archelonAgents"}\n' > "$NH/.config/dms/plugins/AgentsPanel/plugin.json"
printf '{"archelonAgents":{"enabled":true},"predarchAgents":{"enabled":true}}\n' > "$NH/.config/dms/plugin_settings.json"
printf '{"fontFamily":"Inter"}\n' > "$NH/.config/dms/settings.json"
nomig
expect "Agents plugin removed, empty plugins folder too" "$(cat "$TMP/st") $(test -e "$NH/.config/dms/plugins" && echo left || echo gone)" "0 gone"
expect "plugin_settings.json with only Agents entries: deleted" "$(test -e "$NH/.config/dms/plugin_settings.json" && echo left || echo gone)" gone
expect "settings.json untouched" "$(cat "$NH/.config/dms/settings.json")" '{"fontFamily":"Inter"}'
nomig
expect "second run: nothing to do" "$(cat "$TMP/st")" 0
mkdir -p "$NH/.config/dms/plugins/AgentsPanel" "$NH/.config/dms/plugins/DankKDEConnect"
printf '{"archelonAgents":{"enabled":true},"dankKDEConnect":{"enabled":true}}\n' > "$NH/.config/dms/plugin_settings.json"
nomig
expect "other DMS plugins kept, with a warning" \
  "$(cat "$TMP/st") $(ls "$NH/.config/dms/plugins" | flat) $(grep -c 'DMS plugins no longer load in Archelon Shell: DankKDEConnect' "$TMP/out2")" "0 DankKDEConnect 1"
expect "their settings kept, Agents' dropped" "$(pset)" dankKDEConnect
nomig
expect "second run: no change" "$(cat "$TMP/st") $(pset) $(ls "$NH/.config/dms/plugins" | flat)" "0 dankKDEConnect DankKDEConnect"
printf 'not json' > "$NH/.config/dms/plugin_settings.json"
nomig
expect "unreadable plugin_settings.json: left alone" "$(cat "$TMP/st") $(cat "$NH/.config/dms/plugin_settings.json")" "0 not json"
rm -rf "$NH/.config"
nomig
expect "no DMS config at all: nothing to do" "$(cat "$TMP/st") $(test -e "$NH/.config" && echo made || echo none)" "0 none"
expect "new installs don't write plugin_settings.json" "$(grep -c 'plugin_settings' "$ARCHELON_ROOT/steps/50-user-config.sh")" 0
expect "the repo ships no DMS plugins" "$(test -e "$ARCHELON_ROOT/config/dms/plugins" && echo yes || echo no)" no

echo "== 1796073892-shell-app-id"
W=1796073892-shell-app-id
RULES=$CONF/user/rules.lua WS=$CONF/user/workspaces.lua
REPO_RULES=$ARCHELON_ROOT/config/hypr/user/rules.lua REPO_WS=$ARCHELON_ROOT/config/hypr/user/workspaces.lua
expect "repo files match the new id, not the old" \
  "$(grep -c 'archelon[\\.]*shell' "$REPO_RULES") $(grep -c 'archelon\.shell' "$REPO_WS") $(cat "$REPO_RULES" "$REPO_WS" | grep -c 'duxlabs')" "1 1 0"
expect "the shell sets the new id" "$(grep -cx '//@ pragma AppId archelon.shell' "$ARCHELON_ROOT/shell/src/shell.qml")" 1
old_ids() { sed -e 's/"archelon\.shell"/"dev.duxlabs.shell"/g' -e 's/archelon\\\\\.shell/dev\\\\.duxlabs\\\\.shell/g' "$1"; }
reset_conf; rm -f "$CONF/check.sh"
old_ids "$REPO_RULES" > "$RULES"; old_ids "$REPO_WS" > "$WS"
expect "old copies have the old id" "$(cat "$RULES" "$WS" | grep -c 'duxlabs')" 2
migrate
expect "old copies: done, now the same as the repo's" \
  "$MIGRATION_STATUS $(cmp -s "$RULES" "$REPO_RULES" && echo same) $(cmp -s "$WS" "$REPO_WS" && echo same)" "0 same same"
expect "...both backed up" "$(cat "$HOME"/.config/archelon-backup/*/hypr/user/{rules,workspaces}.lua | grep -c 'duxlabs')" 2
sleep 1; migrate
expect "second run: no change, no new backup" \
  "$MIGRATION_STATUS $(cmp -s "$RULES" "$REPO_RULES" && echo same) $(ls "$HOME/.config/archelon-backup" | wc -l)" "0 same 1"

reset_conf
printf -- '-- mine\nlocal function own(class)\n  return class == "dev.duxlabs.shell" or class == "my.app"\nend\n' > "$WS"
migrate
expect "edited workspaces.lua: only the id changes, no rules.lua made" \
  "$MIGRATION_STATUS $(sed -n 3p "$WS") $(test -e "$RULES" && echo made || echo none)" \
  '0   return class == "archelon.shell" or class == "my.app" none'

reset_conf
printf -- '-- nothing of the shell here\n' > "$RULES"
migrate
expect "no old id: left alone, no backup" \
  "$MIGRATION_STATUS $(cat "$RULES") $(test -e "$HOME/.config/archelon-backup" && echo backup || echo none)" \
  "0 -- nothing of the shell here none"

reset_conf; mkdir -p "$TMP/checkout2"
old_ids "$REPO_WS" > "$TMP/checkout2/workspaces.lua"; ln -s "$TMP/checkout2/workspaces.lua" "$WS"
migrate
expect "link into a checkout: left alone" "$MIGRATION_STATUS $(grep -c 'duxlabs' "$TMP/checkout2/workspaces.lua")" "0 1"

reset_conf; rm -rf "$CONF/user"
migrate
expect "no Hyprland user config: nothing to do" "$MIGRATION_STATUS" 0

reset_conf; old_ids "$REPO_RULES" > "$RULES"; old_ids "$REPO_WS" > "$WS"
printf '#!/bin/sh\necho "$*" >> "%s/check.log"\ngrep -q archelon.shell "%s" && exit 1\nexit 0\n' "$TMP" "$WS" > "$CONF/check.sh"
chmod +x "$CONF/check.sh"; rm -f "$TMP/check.log"
migrate
expect "Hyprland rejects it: fails, both old files put back" \
  "$MIGRATION_STATUS $(cat "$RULES" "$WS" | grep -c 'duxlabs') $(flat < "$TMP/check.log")" "1 2  --reload --reload"
printf '#!/bin/sh\necho "$*" >> "%s/check.log"\nexit 0\n' "$TMP" > "$CONF/check.sh"; rm -f "$TMP/check.log"
migrate
expect "Hyprland accepts it: checked, then reloaded" \
  "$MIGRATION_STATUS $(flat < "$TMP/check.log") $(cmp -s "$RULES" "$REPO_RULES" && echo same)" "0  --reload same"

echo "== 1796077500-shell-without-dms"
S=1796077500-shell-without-dms
SD=$TMP/nodms
mkdir -p "$SD/bin" "$SD/apps" "$SD/fakebin"
: > "$TMP/root.log"
# A machine where nothing else needs dux-shell; pacman queries come from a fake pacman.
cat > "$SD/fakebin/pacman" <<'EOF'
#!/bin/sh
case "$1 $2" in
  "-Q hyprpicker"|"-Q accountsservice") exit 1 ;;
  "-Qi dux-shell") printf 'Name            : dux-shell\nRequired By     : %s\n' "${DUX_USERS:-None}" ;;
esac
exit 0
EOF
chmod +x "$SD/fakebin/pacman"
ln -sf "$ARCHELON_ROOT/system/usr/local/bin/archelon-theme" "$SD/bin/archelon-theme"
( export ARCHELON_SUDO=$TMP/bin/log-sudo ARCHELON_BIN=$SD/bin ARCHELON_APPS=$SD/apps ARCHELON_TIDY=$SD/tidy-launcher
  run_migration $S >>"$TMP/out2" 2>&1; echo "$MIGRATION_STATUS" > "$TMP/st" )
expect "is a system migration" "$(migration_scope $S)" system
expect "exits 0" "$(cat "$TMP/st")" 0
expect "installs the new archelon-shell and the commands that called dms" \
  "$(for f in archelon-shell archelon-open-with archelon-theme archelon-style archelon-session archelon-fingerprint; do grep -c "install -Dm755 .*/system/usr/local/bin/$f $SD/bin/$f\$" "$TMP/root.log"; done | flat)" "1 1 0 1 1 1"
expect "...not over a link into a checkout (distro-dev)" "$(readlink "$SD/bin/archelon-theme")" "$ARCHELON_ROOT/system/usr/local/bin/archelon-theme"
expect "built-in plugins, the guide, the launcher tidy-up and the two launcher entries" \
  "$(grep -c 'plugins/power/plugin.toml' "$TMP/root.log") $(grep -c 'AGENTS.md /usr/share/archelon/AGENTS.md$' "$TMP/root.log") $(grep -c "install -Dm755 .*tidy-launcher $SD/tidy-launcher\$" "$TMP/root.log") $(grep -c "$SD/apps/dms-open.desktop\$" "$TMP/root.log") $(grep -c "$SD/apps/dev.duxlabs.shell.notepad.desktop\$" "$TMP/root.log")" "1 1 1 1 1"
expect "one root script for the packages, then the tidy-up runs" \
  "$(grep -c '^bash -c set -eu' "$TMP/root.log") $(tail -1 "$TMP/root.log")" "1 $SD/tidy-launcher"
# The root script, run against the fake pacman (it only prints what it would do).
ROOT_SH=$(sed -n "/^ROOT_SH='/,/'$/p" "migrations/$S.sh" | sed "1s/^ROOT_SH='//;\$s/'\$//")
cat > "$SD/fakebin/pacman-log" <<EOF
#!/bin/sh
echo "pacman \$*" >> "$SD/pacman.log"
exec "$SD/fakebin/pacman" "\$@"
EOF
chmod +x "$SD/fakebin/pacman-log"; ln -sf pacman-log "$SD/fakebin/pacman-run"
run_root() { : > "$SD/pacman.log"; (export PATH=$SD/fakebin:$PATH; sed -e 's/\bpacman /pacman-log /g' -e 's#/etc/systemd#'"$SD"'/etc/systemd#g' <<<"$ROOT_SH" | bash) >"$SD/root.out" 2>&1; }
mkdir -p "$SD/etc/systemd/user/dms.service.d" && echo x > "$SD/etc/systemd/user/dms.service.d/archelon.conf"
run_root
expect "installs only what's missing, keeps the shell's packages as wanted, removes dux-shell" \
  "$(grep -c '^pacman -S --needed --noconfirm  *hyprpicker accountsservice$\|^pacman -S --needed --noconfirm  *accountsservice hyprpicker$' "$SD/pacman.log") $(grep -c '^pacman -D --asexplicit quickshell matugen' "$SD/pacman.log") $(grep -c '^pacman -Rns --noconfirm dux-shell$' "$SD/pacman.log")" "1 1 1"
expect "...in that order (nothing it needs goes with dux-shell)" "$(grep -n '' "$SD/pacman.log" | grep -E -- '-D --asexplicit|-Rns' | cut -d: -f1 | flat | awk '{print ($1 < $2) ? "ok" : "wrong"}')" ok
expect "the dms.service drop-in goes" "$(test -e "$SD/etc/systemd/user/dms.service.d" && echo left || echo gone)" gone
DUX_USERS="dms-greeter" run_root
expect "another package needs dux-shell: kept" "$(grep -c -- '-Rns' "$SD/pacman.log") $(grep -c 'dux-shell kept: dms-greeter still need it' "$SD/root.out")" "0 1"
expect "new installs: no dux-shell, the shell's packages listed" \
  "$(grep -c '^dux-shell' packages/*.txt | awk -F: '{s+=$2} END {print s}') $(for p in quickshell matugen cliphist wl-clipboard accountsservice hyprpicker; do grep -c "^$p\b" packages/desktop.txt; done | flat)" "0 1 1 1 1 1 1"
expect "every package the root script names is in a package list" \
  "$(grep -o 'for p in [a-z0-9 -]*;' "migrations/$S.sh" | sed 's/for p in //;s/;//' | tr ' ' '\n' | while read -r p; do cat packages/*.txt | grep -c "^$p\b"; done | sort -u | flat)" 1

echo "== archelon-shell"
AS=$ARCHELON_ROOT/system/usr/local/bin/archelon-shell
mkdir -p "$SD/qsbin"
printf '#!/bin/sh\necho "quickshell $*" >> "%s/qs.log"\n[ "$1" = list ] && exit 0\nexit 0\n' "$SD" > "$SD/qsbin/quickshell"
chmod +x "$SD/qsbin/quickshell"
as() { (export PATH=$SD/qsbin:$PATH XDG_STATE_HOME=$SD/state; unset ARCHELON_SHELL_DIR; : > "$SD/qs.log"; sh "$AS" "$@" >"$SD/as.out" 2>&1; echo $? > "$SD/as.rc"); }
as ipc call notifications toggle
expect "ipc call goes to Quickshell, for the installed shell" "$(cat "$SD/qs.log")" "quickshell ipc -p /usr/share/archelon/shell call notifications toggle"
as ipc call -- settings set barSpacing -1
expect "...arguments as given, -- too" "$(cat "$SD/qs.log")" "quickshell ipc -p /usr/share/archelon/shell call -- settings set barSpacing -1"
mkdir -p "$SD/devshell" "$SD/state/archelon" && touch "$SD/devshell/shell.qml" && echo "$SD/devshell" > "$SD/state/archelon/shell-dir"
as ipc call lock lock
expect "a dev build named in shell-dir (distro-dev) is used" "$(cat "$SD/qs.log")" "quickshell ipc -p $SD/devshell call lock lock"
rm -rf "$SD/devshell"
as ipc show
expect "...not once it's gone" "$(cat "$SD/qs.log")" "quickshell ipc -p /usr/share/archelon/shell show"
rm -rf "$SD/state"
as status
expect "status: not running (no instance listed)" "$(cat "$SD/as.rc") $(cat "$SD/as.out")" "1 not running (/usr/share/archelon/shell)"
as frobnicate
expect "unknown command: exit 2" "$(cat "$SD/as.rc")" 2
expect "no dms anywhere in it but stopping an old one" "$(grep -v '^ *#' "$AS" | grep -c '\bdms\b')" 3

echo "== 1796077501-binds-call-archelon-shell"
W=1796077501-binds-call-archelon-shell
REPO_BINDS=$ARCHELON_ROOT/config/hypr/user/binds.lua REPO_INPUT=$ARCHELON_ROOT/config/hypr/user/input.lua
BINDS=$CONF/user/binds.lua INPUT=$CONF/user/input.lua
expect "the repo's binds and gestures call archelon-shell" \
  "$(cat "$REPO_BINDS" "$REPO_INPUT" | grep -c 'dms ipc\|dms(') $(grep -c 'shell("\|shell(\[\[' "$REPO_BINDS") $(grep -c 'archelon-shell ipc call hypr' "$REPO_INPUT")" "0 17 0"
# Before: the helper was dms(...) running `dms ipc call`, two columns wider.
old_binds() {
  python3 - "$1" <<'PY'
import re, sys
s = open(sys.argv[1]).read()
s = s.replace('local function shell(cmd) return hl.dsp.exec_cmd("archelon-shell ipc call " .. cmd) end',
              'local function dms(cmd) return hl.dsp.exec_cmd("dms ipc call " .. cmd) end')
s = re.sub(r'\bshell\(("[^"\n]*"|\[\[[^\]\n]*\]\])\),( +)', lambda m: 'dms(' + m.group(1) + '),' + m.group(2) + '  ', s)
s = s.replace('archelon-shell ipc call', 'dms ipc call')
s = s.replace("-- Shell -------------------------------------------------------------------",
              "-- Shell (DMS) ---------------------------------------------------------------")
s = s.replace("(the shell's cheatsheet, uses the descriptions)", "(DMS cheatsheet, uses the descriptions)")
s = s.replace("-- Media keys (through the shell so you get its on-screen popups) -------------",
              "-- Media keys (through DMS so you get its on-screen popups) -------------------")
print(s, end="")
PY
}
reset_conf; rm -f "$CONF/check.sh"
old_binds "$REPO_BINDS" > "$BINDS"; old_binds "$REPO_INPUT" > "$INPUT"
expect "old copies call dms" "$(cat "$BINDS" "$INPUT" | grep -c 'dms ipc call') $(grep -c 'dms("\|dms(\[\[' "$BINDS")" "1 17"
migrate
expect "old copies: done, now the same as the repo's" \
  "$MIGRATION_STATUS $(cmp -s "$BINDS" "$REPO_BINDS" && echo same) $(cmp -s "$INPUT" "$REPO_INPUT" && echo same)" "0 same same"
expect "...both backed up" "$(cat "$HOME"/.config/archelon-backup/*/hypr/user/{binds,input}.lua | grep -c 'dms ipc call')" 1
sleep 1; migrate
expect "second run: no change, no new backup" \
  "$MIGRATION_STATUS $(cmp -s "$BINDS" "$REPO_BINDS" && echo same) $(ls "$HOME/.config/archelon-backup" | wc -l)" "0 same 1"

reset_conf
printf -- '-- mine\nlocal function dms(cmd) return hl.dsp.exec_cmd("dms ipc call " .. cmd) end\nlocal shell = "zsh"\nhl.bind("SUPER + J", dms("notepad toggle"))\n' > "$CONF/user/local.lua"
migrate
expect "your own local.lua: the command changes; dms(...) kept where shell is taken" \
  "$MIGRATION_STATUS $(grep -c 'archelon-shell ipc call' "$CONF/user/local.lua") $(grep -c 'dms("notepad toggle")' "$CONF/user/local.lua")" "0 1 1"

reset_conf
printf -- '-- nothing of the shell here\n' > "$BINDS"
migrate
expect "no dms in it: left alone, no backup" \
  "$MIGRATION_STATUS $(cat "$BINDS") $(test -e "$HOME/.config/archelon-backup" && echo backup || echo none)" \
  "0 -- nothing of the shell here none"

reset_conf; mkdir -p "$TMP/checkout3"
old_binds "$REPO_BINDS" > "$TMP/checkout3/binds.lua"; ln -s "$TMP/checkout3/binds.lua" "$BINDS"
migrate
expect "link into a checkout: left alone" "$MIGRATION_STATUS $(grep -c 'dms ipc call' "$TMP/checkout3/binds.lua")" "0 1"

reset_conf; old_binds "$REPO_BINDS" > "$BINDS"; old_binds "$REPO_INPUT" > "$INPUT"
printf '#!/bin/sh\necho "$*" >> "%s/check.log"\ngrep -q archelon-shell "%s" && exit 1\nexit 0\n' "$TMP" "$BINDS" > "$CONF/check.sh"
chmod +x "$CONF/check.sh"; rm -f "$TMP/check.log"
migrate
expect "Hyprland rejects it: fails, both old files put back" \
  "$MIGRATION_STATUS $(cat "$BINDS" "$INPUT" | grep -c 'dms ipc call') $(flat < "$TMP/check.log")" "1 1  --reload --reload"
printf '#!/bin/sh\necho "$*" >> "%s/check.log"\nexit 0\n' "$TMP" > "$CONF/check.sh"; rm -f "$TMP/check.log"
migrate
expect "Hyprland accepts it: checked, then reloaded" \
  "$MIGRATION_STATUS $(flat < "$TMP/check.log") $(cmp -s "$BINDS" "$REPO_BINDS" && echo same)" "0  --reload same"

echo "== 1796086900-no-agent-commands"
G=1796086900-no-agent-commands
mkdir -p "$TMP/agent-bin"; touch "$TMP/agent-bin/archelon-agent" "$TMP/agent-bin/archelon-ask" "$TMP/agent-bin/archelon-agent-usage"
: > "$TMP/root.log"
ARCHELON_BIN=$TMP/agent-bin run_migration $G >>"$TMP/out2" 2>&1
expect "is a system migration" "$(migration_scope $G)" system
expect "archelon-agent and archelon-ask go, the usage command stays" \
  "$MIGRATION_STATUS $(grep -c "^rm -f $TMP/agent-bin/archelon-a" "$TMP/root.log") $(grep -c 'archelon-agent-usage' "$TMP/root.log")" "0 2 0"
expect "the archelon-plugin-create that opens an agent in a terminal comes" \
  "$(grep -c 'install -Dm755 .*/archelon-plugin-create /usr/local/bin/archelon-plugin-create' "$TMP/root.log")" 1

echo "== 1796086901-no-archpilot-no-agent-surface"
W=1796086901-no-archpilot-no-agent-surface
OLD=$ARCHELON_ROOT/tests/fixtures/hypr-with-agent-surface   # the config as 0.10.9 shipped it
REPO=$ARCHELON_ROOT/config/hypr
old_surface() { reset_conf; cp "$OLD/hyprland.lua" "$CONF/"; cp "$OLD"/user/*.lua "$CONF/user/"; rm -f "$CONF/check.sh"; }
mentions() { cat "$CONF/hyprland.lua" "$CONF"/user/*.lua | grep -cE 'archelon-agent|special:agent|agent surface|archpilot|hide_surfaces' || true; }
old_surface
AP=$HOME/.local/share/archpilot
mkdir -p "$AP" "$HOME/.local/bin" "$HOME/.local/share/applications" "$HOME/.config/archpilot" "$HOME/.config/archelon"
touch "$AP/archpilot.py" "$HOME/.local/bin/archpilot" "$HOME/.local/share/applications/archpilot.desktop" \
      "$HOME/.config/archpilot/config.json" "$HOME/.config/archelon/agent" "$HOME/.config/archelon/agent-spaces"
expect "the old config has the surface and archpilot" "$( (($(mentions) > 20)) && echo yes)" yes
migrate
expect "old config: nothing of the surface or archpilot left" "$MIGRATION_STATUS $(mentions)" "0 0"
expect "...Super + C, Super + Shift + + and Super + Alt + A are free" \
  "$(grep -cE 'M\("(C|SHIFT \+ equal|ALT \+ A)"\)' "$CONF/user/binds.lua")" 0
expect "...user/archpilot.lua is gone, and nothing loads it" \
  "$(test -e "$CONF/user/archpilot.lua" && echo there || echo gone) $(grep -c 'user.archpilot' "$CONF/hyprland.lua")" "gone 0"
LUAC=$(command -v luac || command -v luac5.4 || true)   # Ubuntu (CI) names it luac5.4
if [[ -n $LUAC ]]; then
  expect "...every file still parses" "$(for f in "$CONF/hyprland.lua" "$CONF"/user/*.lua; do "$LUAC" -p "$f" || echo bad; done 2>&1 | wc -l)" 0
else
  echo "  skip  ...every file still parses (no luac here)"
fi
expect "...the other shortcuts, rules and swipes are kept" \
  "$(grep -c 'toggle_desktop' "$CONF/user/binds.lua") $(grep -c 'fix-xwayland-drags' "$CONF/user/rules.lua") $(grep -c 'openOverview' "$CONF/user/input.lua")" "1 1 1"
expect "...the old files are backed up" \
  "$(find "$HOME/.config/archelon-backup" -name '*.lua' | wc -l) $(grep -c 'archelon-agent toggle' "$HOME"/.config/archelon-backup/*/hypr/user/binds.lua)" "7 1"
expect "the archpilot app goes, its chats and settings stay" \
  "$(for p in "$AP" "$HOME/.local/bin/archpilot" "$HOME/.local/share/applications/archpilot.desktop" "$HOME/.config/archelon/agent" "$HOME/.config/archelon/agent-spaces"; do test -e "$p" && echo there; done | wc -l) $(test -e "$HOME/.config/archpilot/config.json" && echo kept)" "0 kept"
sleep 1; migrate
expect "twice: nothing more" "$MIGRATION_STATUS $(ls "$HOME/.config/archelon-backup" | wc -l)" "0 1"

old_surface
printf '\n-- mine\nbind(M("C"), hl.dsp.exec_cmd("my-thing"), "Mine")\n' >> "$CONF/user/binds.lua"
printf '\n-- mine too\nhl.window_rule({ name = "mine", match = { class = "x" }, float = true })\n' >> "$CONF/user/rules.lua"
migrate
expect "your own Super + C is kept; rules after the surface's go with it, into the backup" \
  "$MIGRATION_STATUS $(grep -c 'my-thing' "$CONF/user/binds.lua") $(grep -c 'mine too' "$CONF/user/rules.lua") $(grep -c 'mine too' "$HOME"/.config/archelon-backup/*/hypr/user/rules.lua)" "0 1 0 1"

reset_conf; cp "$REPO/hyprland.lua" "$CONF/"; cp "$REPO"/user/*.lua "$CONF/user/"
migrate
expect "a new config: left alone, no backup" "$MIGRATION_STATUS $(test -e "$HOME/.config/archelon-backup" && echo backup || echo none)" "0 none"

old_surface
printf '#!/bin/sh\necho "$*" >> "%s/check.log"\ngrep -q archelon-agent "%s" || exit 1\nexit 0\n' "$TMP" "$CONF/user/binds.lua" > "$CONF/check.sh"
chmod +x "$CONF/check.sh"; rm -f "$TMP/check.log"
migrate
expect "Hyprland rejects it: fails, the old files put back" \
  "$MIGRATION_STATUS $(grep -c 'archelon-agent toggle' "$CONF/user/binds.lua") $(test -e "$CONF/user/archpilot.lua" && echo there) $(flat < "$TMP/check.log")" "1 1 there  --reload --reload"
rm -rf "$CONF" "$HOME/.config/archpilot"

echo "== 1796086902-claude-status-line"
L=1796086902-claude-status-line
CS=$HOME/.claude/settings.json
mkdir -p "$HOME/.claude"
if [[ -x /usr/local/bin/archelon-agent-statusline ]]; then
  printf '{"model": "opus", "statusLine": {"type": "command", "command": "/usr/local/bin/predarch-agent-statusline"}}\n' > "$CS"
  run_migration $L >>"$TMP/out2" 2>&1
  expect "the old command's name becomes the new one, other settings kept" \
    "$MIGRATION_STATUS $(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["statusLine"]["command"], d["model"])' "$CS")" \
    "0 /usr/local/bin/archelon-agent-statusline opus"
  printf '{"statusLine": {"type": "command", "command": "my-own-line"}}\n' > "$CS"
  run_migration $L >>"$TMP/out2" 2>&1
  expect "your own status line is left alone" "$MIGRATION_STATUS $(grep -c my-own-line "$CS")" "0 1"
else
  printf '{"statusLine": {"type": "command", "command": "/usr/local/bin/predarch-agent-statusline"}}\n' > "$CS"
  run_migration $L >>"$TMP/out2" 2>&1
  expect "no archelon-agent-statusline here: nothing changes" "$MIGRATION_STATUS $(grep -c predarch "$CS")" "0 1"
fi
rm -rf "$HOME/.claude"

echo "== 1796253918-trust-the-drivers"
N=1796253918-trust-the-drivers
expect "is a system migration" "$(migration_scope $N)" system
# (The one modprobe.d file blocks unused network protocols and filesystems: hardening, no driver.)
expect "Archelon ships no driver tuning" \
  "$(find "$ARCHELON_ROOT/system/etc/modprobe.d" "$ARCHELON_ROOT/system/etc/udev/rules.d" "$ARCHELON_ROOT/hardware" \
     -mindepth 1 ! -name 30-archelon-hardening.conf 2>/dev/null | wc -l)" 0
nn=$TMP/nn
mkdir -p "$nn/bin" "$nn/lib" "$nn/etc/modprobe.d" "$nn/etc/udev/rules.d" "$nn/etc/sysctl.d" \
  "$nn/etc/systemd/system/nvidia-powerd.service.d" "$nn/etc/systemd/system/bluetooth.service.d"
touch "$nn/bin/archelon-gpu" "$nn/lib/nvidia-power" "$nn/etc/modprobe.d/archelon-nvidia.conf" \
  "$nn/etc/modprobe.d/archelon-nvidia-off.conf" "$nn/etc/modprobe.d/archelon-wifi-region.conf" \
  "$nn/etc/udev/rules.d/61-archelon-gpu.rules" "$nn/etc/udev/rules.d/62-archelon-nvidia-pm.rules" \
  "$nn/etc/udev/rules.d/63-archelon-nvidia-off.rules" "$nn/etc/sysctl.d/90-archelon-zram-eager.conf" \
  "$nn/etc/systemd/system/nvidia-powerd.service.d/archelon-no-vm.conf" \
  "$nn/etc/systemd/system/bluetooth.service.d/archelon-mt7925.conf"
: > "$TMP/root.log"
ARCHELON_BIN=$nn/bin ARCHELON_LIB=$nn/lib ARCHELON_ETC=$nn/etc run_migration $N >>"$TMP/out2" 2>&1
expect "the tuning goes, the Wi-Fi region stays, hypr-session comes" \
  "$MIGRATION_STATUS $(find "$nn" -type f | sed "s|$nn/||" | sort | flat) $(grep -c "install -Dm755 .*/hypr-session $nn/bin/hypr-session" "$TMP/root.log")" \
  "0 bin/hypr-session etc/modprobe.d/archelon-wifi-region.conf 1"

echo "== 1796253919-beacon-binds"
W=1796253919-beacon-binds
reset_conf; cp "$ARCHELON_ROOT/tests/fixtures/hypr-with-agent-surface/user/binds.lua" "$CONF/user/binds.lua"
migrate
expect "binds call Beacon by its name, the description column stays put" \
  "$MIGRATION_STATUS $(grep -c 'archelonSpotlight' "$CONF/user/binds.lua") $(grep -cF "shell(\"beacon toggle\"),$(printf '%16s' '')\"Beacon" "$CONF/user/binds.lua")" "0 0 2"
reset_conf; cp "$ARCHELON_ROOT/config/hypr/user/binds.lua" "$CONF/user/binds.lua"
migrate
expect "the repo's binds: nothing to change" "$MIGRATION_STATUS $(cmp -s "$CONF/user/binds.lua" "$ARCHELON_ROOT/config/hypr/user/binds.lua" && echo same)" "0 same"

echo "== hypr-session"
expect "hypr-session: Hyprland picks the GPUs" "$(grep -c 'archelon-gpu\|archelon-igpu\|archelon-dgpu' "$ARCHELON_ROOT/system/usr/local/bin/hypr-session")" 0

echo "== 1796092000-theme-opens-beacon"
T=1796092000-theme-opens-beacon
mkdir -p "$TMP/th/bin" "$TMP/th/path"; : > "$TMP/root.log"
ARCHELON_BIN=$TMP/th/bin run_migration $T >>"$TMP/out2" 2>&1
expect "installs the archelon-theme that opens Beacon" \
  "$MIGRATION_STATUS $(grep -c "install -Dm755 .*/archelon-theme $TMP/th/bin/archelon-theme" "$TMP/root.log")" "0 1"
# With nothing to set it asks the shell for Beacon's Themes page, and falls back to a search on a shell without it.
printf '#!/bin/sh\necho "$*" >> "%s/th/calls"\ncase "$*" in *"beacon plugin"*) echo "Function not found." ;; esac\n' "$TMP" > "$TMP/th/path/archelon-shell"
chmod +x "$TMP/th/path/archelon-shell"; : > "$TMP/th/calls"
PATH="$TMP/th/path:$PATH" HOME=$TMP/th python3 "$ARCHELON_ROOT/system/usr/local/bin/archelon-theme" >/dev/null 2>&1
expect "archelon-theme alone: Beacon's Themes page, or a search on an older shell" "$(flat < "$TMP/th/calls")" \
  "ipc call beacon plugin themes ipc call beacon search theme"

echo "== 1796096188-desktop-slides-right"
W=1796096188-desktop-slides-right
WSL=$CONF/user/workspaces.lua
NEW=$ARCHELON_ROOT/config/hypr/user/workspaces.lua
old_ws() { awk '/^-- Leaving the desktop slides/ { skip = 1 } /^return M$/ { skip = 0 } !skip' "$NEW" > "$WSL"; }
reset_conf; old_ws
expect "the old copy has no side for the slide" "$(grep -c 'slidefade right' "$WSL")" 0
migrate
expect "old copy: now the same as the repo's" "$MIGRATION_STATUS $(cmp -s "$WSL" "$NEW" && echo same)" "0 same"
expect "old copy: backed up" "$(ls "$HOME"/.config/archelon-backup/*/hypr/user/workspaces.lua | wc -l)" 1
sleep 1; migrate
expect "second run: no change, no new backup" "$MIGRATION_STATUS $(cmp -s "$WSL" "$NEW" && echo same) $(ls "$HOME/.config/archelon-backup" | wc -l)" "0 same 1"
reset_conf; printf 'local M = {}\nreturn M -- mine\n' > "$WSL"
migrate
expect "a workspaces.lua of the user's own: left alone" "$MIGRATION_STATUS $(grep -c 'slidefade' "$WSL")" "0 0"
reset_conf; old_ws
printf '#!/bin/sh\ngrep -q "slidefade right" "%s" && exit 1\nexit 0\n' "$WSL" > "$CONF/check.sh"; chmod +x "$CONF/check.sh"
migrate
expect "rejected by Hyprland: fails, old file put back" "$MIGRATION_STATUS $(grep -c 'slidefade right' "$WSL")" "1 0"

echo "== 1796096680-swipe-follows-fingers"
W=1796096680-swipe-follows-fingers
INP=$CONF/user/input.lua
# What these migrations leave is 0.10.17's workspaces.lua; a later one adds to it.
git -C "$ARCHELON_ROOT" show d300322:config/hypr/user/workspaces.lua > "$TMP/ws-0.10.17.lua" 2>/dev/null && NEW=$TMP/ws-0.10.17.lua
old_swipe() {   # the two files as they were before the swipe followed the fingers
  git -C "$ARCHELON_ROOT" show 9d9298d:config/hypr/user/input.lua > "$INP"
  git -C "$ARCHELON_ROOT" show 9d9298d:config/hypr/user/workspaces.lua > "$WSL"
}
if git -C "$ARCHELON_ROOT" cat-file -e 9d9298d 2>/dev/null; then
  reset_conf; old_swipe
  migrate
  # (The swipe up/down of that release: Mission Control's own migration changes it later.)
  expect "old copies: input.lua now the same as the repo's" "$MIGRATION_STATUS $(cmp -s "$INP" <(git -C "$ARCHELON_ROOT" show d295a53:config/hypr/user/input.lua | hover_focus) && echo same)" "0 same"
  expect "old copies: workspaces.lua knows what lies each way, and keeps the desktop" \
    "$(grep -c '^function M.neighbour' "$WSL") $(grep -c 'persistent = true' "$WSL")" "1 1"
  expect "old copies: backed up" "$(ls "$HOME"/.config/archelon-backup/*/hypr/user | flat)" "input.lua workspaces.lua"
  W=1796096188-desktop-slides-right; sleep 1; migrate; W=1796096680-swipe-follows-fingers
  expect "with the slide's migration too: workspaces.lua the same as the repo's" "$(cmp -s "$WSL" "$NEW" && echo same)" same
  expect "and it still loads" "$(cd "$ARCHELON_ROOT" && lua -e 'hl = { on = function() end, get_workspaces = function() return {} end, get_active_monitor = function() end, get_active_workspace = function() end, animation = function() end, workspace_rule = function() end }' -e "dofile('$WSL')" 2>&1)" ""
  sleep 1; migrate
  expect "second run: no change, no new backup" "$MIGRATION_STATUS $(cmp -s "$WSL" "$NEW" && echo same) $(ls "$HOME/.config/archelon-backup" | wc -l)" "0 same 2"
  reset_conf; old_swipe
  sed -i 's/step(dx < 0 and 1 or -1)/step(dx < 0 and -1 or 1)/' "$INP"; cp "$INP" "$TMP/mine.lua"
  migrate
  expect "a swipe the user changed: both files left alone, no backup" \
    "$MIGRATION_STATUS $(cmp -s "$INP" "$TMP/mine.lua" && echo same) $(grep -c '^function M.neighbour' "$WSL") $(ls "$HOME/.config/archelon-backup" 2>/dev/null | wc -l)" "0 same 0 0"
  reset_conf; old_swipe
  printf '#!/bin/sh\ngrep -q "M.neighbour" "%s" && exit 1\nexit 0\n' "$WSL" > "$CONF/check.sh"; chmod +x "$CONF/check.sh"
  migrate
  expect "rejected by Hyprland: fails, both old files put back" \
    "$MIGRATION_STATUS $(grep -c 'action = "workspace"' "$INP") $(grep -c '^function M.neighbour' "$WSL")" "1 0 0"
fi

echo "== 1796097078-no-super-ring"
W=1796097078-no-super-ring
SK=$CONF/user/superkeys.lua
BINDS=$CONF/user/binds.lua
if git -C "$ARCHELON_ROOT" cat-file -e 9d9298d 2>/dev/null; then
  old_ring() {
    reset_conf
    git -C "$ARCHELON_ROOT" show 9d9298d:config/hypr/user/superkeys.lua > "$SK"
    git -C "$ARCHELON_ROOT" show 9d9298d:config/hypr/user/binds.lua > "$BINDS"
    git -C "$ARCHELON_ROOT" show 9d9298d:config/hypr/AGENTS.md > "$CONF/AGENTS.md"
    mkdir -p "$XDG_CONFIG_HOME/archelon"; echo off > "$XDG_CONFIG_HOME/archelon/super-keys"
  }
  old_ring
  migrate
  expect "old copies: superkeys.lua now the repo's" "$MIGRATION_STATUS $(cmp -s "$SK" "$ARCHELON_ROOT/config/hypr/user/superkeys.lua" && echo same)" "0 same"
  expect "old copies: no Super + H bind, nothing else about the ring" "$(grep -c 'hush\|Super ring' "$BINDS")" 0
  expect "old copies: every other bind still there" \
    "$(diff <(git -C "$ARCHELON_ROOT" show 9d9298d:config/hypr/user/binds.lua) "$BINDS" | grep -c '^>') $(diff <(git -C "$ARCHELON_ROOT" show 9d9298d:config/hypr/user/binds.lua) "$BINDS" | grep -c '^<')" "2 5"
  expect "old copies: the guide no longer mentions it, the preference is gone" \
    "$(grep -c 'Super ring' "$CONF/AGENTS.md") $([[ -e $XDG_CONFIG_HOME/archelon/super-keys ]] && echo there || echo gone)" "0 gone"
  expect "old copies: backed up" "$(ls "$HOME"/.config/archelon-backup/*/hypr/user | flat)" "binds.lua superkeys.lua"
  sleep 1; migrate
  expect "second run: no new backup" "$MIGRATION_STATUS $(ls "$HOME/.config/archelon-backup" | wc -l)" "0 1"
  old_ring
  printf '#!/bin/sh\ngrep -q "M.hush" "%s" || exit 1\nexit 0\n' "$SK" > "$CONF/check.sh"; chmod +x "$CONF/check.sh"
  migrate
  expect "rejected by Hyprland: fails, the old files put back" "$MIGRATION_STATUS $(grep -c 'M.hush' "$SK") $(grep -c 'hush()' "$BINDS")" "1 1 1"
fi

echo "== 1796099252-arrows-walk-the-row"
W=1796099252-arrows-walk-the-row
BINDS=$CONF/user/binds.lua
WSF=$CONF/user/workspaces.lua
if git -C "$ARCHELON_ROOT" cat-file -e c36bed2 2>/dev/null; then
  old_arrows() {
    reset_conf
    for f in binds workspaces look; do git -C "$ARCHELON_ROOT" show "d300322:config/hypr/user/$f.lua" > "$CONF/user/$f.lua"; done
  }
  old_arrows
  migrate
  expect "old copies: all three now 0.10.18's" \
    "$MIGRATION_STATUS $(for f in binds workspaces look; do cmp -s "$CONF/user/$f.lua" <(git -C "$ARCHELON_ROOT" show "c36bed2:config/hypr/user/$f.lua") && echo same; done | flat)" "0 same same same"
  expect "old copies: backed up" "$(ls "$HOME"/.config/archelon-backup/*/hypr/user | flat)" "binds.lua look.lua workspaces.lua"
  sleep 1; migrate
  expect "second run: no new backup" "$MIGRATION_STATUS $(ls "$HOME/.config/archelon-backup" | wc -l)" "0 1"
  old_arrows
  sed -i 's/hl.dsp.focus({ direction = dir })/hl.dsp.focus({ direction = dir }) -- mine/' "$BINDS"
  cp "$BINDS" "$TMP/mine.lua"
  migrate
  expect "own arrow binds: left alone" "$MIGRATION_STATUS $(cmp -s "$BINDS" "$TMP/mine.lua" && echo same)" "0 same"
  old_arrows
  printf '#!/bin/sh\ngrep -q "ws.carry" "%s" && exit 1\nexit 0\n' "$BINDS" > "$CONF/check.sh"; chmod +x "$CONF/check.sh"
  migrate
  expect "rejected by Hyprland: fails, the old files put back" "$MIGRATION_STATUS $(grep -c 'carry' "$BINDS" "$WSF" | flat)" "1 $BINDS:0 $WSF:0"
fi

echo "== 1796116879-no-herdr-key"
W=1796116879-no-herdr-key
BINDS=$CONF/user/binds.lua
if git -C "$ARCHELON_ROOT" cat-file -e 2a5e26e 2>/dev/null; then
  reset_conf
  git -C "$ARCHELON_ROOT" show 2a5e26e:config/hypr/user/binds.lua > "$BINDS"
  migrate
  expect "0.10.21 copy: now the repo's (before Alt + Shift + 5)" "$MIGRATION_STATUS $(cmp -s "$BINDS" <(no_capture_key | no_classic_keys | no_switcher_keys | old_beacon_binds) && echo same)" "0 same"
  sleep 1; migrate
  expect "second run: no change, no new backup" "$MIGRATION_STATUS $(grep -c herdr "$BINDS") $(ls "$HOME/.config/archelon-backup" | wc -l)" "0 0 1"
  reset_conf
  git -C "$ARCHELON_ROOT" show 2a5e26e:config/hypr/user/binds.lua | sed 's/"herdr: coding agents side by side"/"Mine"/' > "$BINDS"; cp "$BINDS" "$TMP/mine.lua"
  migrate
  expect "herdr key edited: left alone, no backup" "$MIGRATION_STATUS $(cmp -s "$BINDS" "$TMP/mine.lua" && echo same) $(ls "$HOME/.config/archelon-backup" 2>/dev/null | wc -l)" "0 same 0"
fi

echo "== 1796165560-capture-toolbar-key"
W=1796165560-capture-toolbar-key
BINDS=$CONF/user/binds.lua
reset_conf
no_capture_key > "$BINDS"
migrate
expect "a copy without it: now the repo's" "$MIGRATION_STATUS $(cmp -s "$BINDS" "$ARCHELON_ROOT/config/hypr/user/binds.lua" && echo same)" "0 same"
sleep 1; migrate
expect "second run: one key, no new backup" "$MIGRATION_STATUS $(grep -c '"ALT + SHIFT + 5"' "$BINDS") $(ls "$HOME/.config/archelon-backup" | wc -l)" "0 1 1"
reset_conf
no_capture_key > "$BINDS"
printf 'bind("ALT + SHIFT + 5", hl.dsp.exec_cmd("mine"), "Mine")\n' >> "$BINDS"; cp "$BINDS" "$TMP/mine.lua"
migrate
expect "Alt + Shift + 5 already yours: left alone" "$MIGRATION_STATUS $(cmp -s "$BINDS" "$TMP/mine.lua" && echo same)" "0 same"
reset_conf
no_capture_key > "$BINDS"
printf '#!/bin/sh\ngrep -q "capture toolbar" "%s" && exit 1\nexit 0\n' "$BINDS" > "$CONF/check.sh"; chmod +x "$CONF/check.sh"
migrate
expect "rejected by Hyprland: fails, the old file put back" "$MIGRATION_STATUS $(grep -c 'capture toolbar' "$BINDS")" "1 0"

echo "== 1796166421-classic-desktop-config"
W=1796166421-classic-desktop-config
# The repo's binds.lua and rules.lua as they were before the Classic desktop.
pre_classic() {
  python3 - "$ARCHELON_ROOT/config/hypr/user/binds.lua" "$ARCHELON_ROOT/config/hypr/user/rules.lua" "$CONF/user" <<'PY2'
import re, sys
binds, rules, out = sys.argv[1:4]
s = open(binds).read()
s = re.sub(r"-- Classic desktop \(user/classic\.lua\).*?\nbind\(M\(\"H\"\).*?\n", "", s, flags=re.S)
s = s.replace(" (Classic: snap, user/classic.lua)", "")
s = s.replace('function() classic.arrow(dir) end,     "Swap window " .. dir .. " (Classic desktop: snap)")', 'hl.dsp.window.swap({ direction = dir }), "Swap window " .. dir)')
open(out + "/binds.lua", "w").write(s)
s = open(rules).read()
s = re.sub(r"-- Apps' own maximise requests.*?\nlocal suppress_maximize = ", "", s, flags=re.S)
s = s.replace("\n\nreturn { suppress_maximize = suppress_maximize }\n", "\n")
open(out + "/rules.lua", "w").write(s)
PY2
}
reset_conf
pre_classic
migrate
expect "an old config: binds.lua as the repo's" "$MIGRATION_STATUS $(cmp -s "$CONF/user/binds.lua" "$ARCHELON_ROOT/config/hypr/user/binds.lua" && echo same)" "0 same"
expect "  rules.lua as the repo's" "$(cmp -s "$CONF/user/rules.lua" "$ARCHELON_ROOT/config/hypr/user/rules.lua" && echo same)" "same"
expect "  classic.lua as the repo's" "$(cmp -s "$CONF/user/classic.lua" "$ARCHELON_ROOT/config/hypr/user/classic.lua" && echo same)" "same"
migrate
expect "second run: nothing doubled" "$MIGRATION_STATUS $(grep -cF 'require("user.classic")' "$CONF/user/binds.lua") $(grep -c '^return' "$CONF/user/rules.lua")" "0 1 1"
reset_conf
pre_classic
printf 'bind(M("H"), hl.dsp.exec_cmd("mine"), "Mine")\n' >> "$CONF/user/binds.lua"
migrate
expect "Super + H already yours: left alone, Super + Shift + K added" "$MIGRATION_STATUS $(grep -c 'M("H")' "$CONF/user/binds.lua") $(grep -c 'SHIFT + K' "$CONF/user/binds.lua")" "0 1 1"
reset_conf
pre_classic
cp "$CONF/user/binds.lua" "$TMP/old-binds.lua"
printf '#!/bin/sh\ngrep -q "user.classic" "%s" && exit 1\nexit 0\n' "$CONF/user/binds.lua" > "$CONF/check.sh"; chmod +x "$CONF/check.sh"
migrate
expect "rejected by Hyprland: fails, the old files put back" "$MIGRATION_STATUS $(cmp -s "$CONF/user/binds.lua" "$TMP/old-binds.lua" && echo same) $([[ -e $CONF/user/classic.lua ]] && echo left || echo gone)" "1 same gone"

echo "== 1796177509-alt-tab-click-to-focus"
W=1796177509-alt-tab-click-to-focus
# The repo's binds.lua and input.lua as they were before.
pre_switcher() {
  no_switcher_keys < "$ARCHELON_ROOT/config/hypr/user/binds.lua" > "$CONF/user/binds.lua"
  hover_focus < "$ARCHELON_ROOT/config/hypr/user/input.lua" > "$CONF/user/input.lua"
}
reset_conf
pre_switcher
expect "the old binds really are old" "$(grep -c "Cycle windows" "$CONF/user/binds.lua")" 1
migrate
expect "an old config: binds.lua as the repo's" "$MIGRATION_STATUS $(cmp -s "$CONF/user/binds.lua" "$ARCHELON_ROOT/config/hypr/user/binds.lua" && echo same)" "0 same"
expect "  input.lua as the repo's" "$(cmp -s "$CONF/user/input.lua" "$ARCHELON_ROOT/config/hypr/user/input.lua" && echo same)" "same"
expect "  switcher.lua as the repo's" "$(cmp -s "$CONF/user/switcher.lua" "$ARCHELON_ROOT/config/hypr/user/switcher.lua" && echo same)" "same"
migrate
expect "second run: nothing doubled" "$MIGRATION_STATUS $(grep -cF 'require("user.switcher")' "$CONF/user/binds.lua")" "0 1"
reset_conf
pre_switcher
sed -i 's/follow_mouse = 1,   -- focus follows the pointer/follow_mouse = 0,/' "$CONF/user/input.lua"
printf 'bind("ALT + F4", hl.dsp.exec_cmd("mine"), "Mine")\n' >> "$CONF/user/binds.lua"
migrate
expect "your own focus setting and Alt + F4: left alone" "$MIGRATION_STATUS $(grep -c 'follow_mouse = 0,' "$CONF/user/input.lua") $(grep -c 'ALT + F4' "$CONF/user/binds.lua") $(grep -cF 'require("user.switcher")' "$CONF/user/binds.lua")" "0 1 1 1"
reset_conf
pre_switcher
sed -i 's/end, "Cycle windows")/end, "Mine")/' "$CONF/user/binds.lua"
migrate
expect "Alt + Tab changed by you: left alone" "$MIGRATION_STATUS $(grep -c "end, .Mine.)" "$CONF/user/binds.lua")" "0 1"
reset_conf
pre_switcher
cp "$CONF/user/binds.lua" "$TMP/old-binds.lua"
printf '#!/bin/sh\ngrep -q "user.switcher" "%s" && exit 1\nexit 0\n' "$CONF/user/binds.lua" > "$CONF/check.sh"; chmod +x "$CONF/check.sh"
migrate
expect "rejected by Hyprland: fails, the old files put back" "$MIGRATION_STATUS $(cmp -s "$CONF/user/binds.lua" "$TMP/old-binds.lua" && echo same) $(grep -c 'follow_mouse = 1,' "$CONF/user/input.lua") $([[ -e $CONF/user/switcher.lua ]] && echo left || echo gone)" "1 same 1 gone"

echo "== 1796265778-mission-swipe-never-missed"
W=1796265778-mission-swipe-never-missed
INP=$CONF/user/input.lua
if git -C "$ARCHELON_ROOT" cat-file -e 98011df 2>/dev/null; then
  reset_conf; rm -f "$CONF/check.sh"
  git -C "$ARCHELON_ROOT" show 98011df:config/hypr/user/input.lua > "$INP"
  migrate
  expect "old copy: now the same as the repo's, backed up" \
    "$MIGRATION_STATUS $(cmp -s "$INP" "$ARCHELON_ROOT/config/hypr/user/input.lua" && echo same) $(ls "$HOME"/.config/archelon-backup/*/hypr/user | flat)" "0 same input.lua"
  sleep 1; migrate
  expect "second run: no new backup" "$MIGRATION_STATUS $(ls "$HOME/.config/archelon-backup" | wc -l)" "0 1"
  reset_conf
  git -C "$ARCHELON_ROOT" show 98011df:config/hypr/user/input.lua | sed 's/MISSION_DISTANCE = 260/MISSION_DISTANCE = 300/' > "$INP"; cp "$INP" "$TMP/mine.lua"
  migrate
  expect "a swipe you changed: left alone, no backup" \
    "$MIGRATION_STATUS $(cmp -s "$INP" "$TMP/mine.lua" && echo same) $(ls "$HOME/.config/archelon-backup" 2>/dev/null | wc -l)" "0 same 0"
fi

echo "== 1796321799-foot-and-zsh-yours"
W=1796321799-foot-and-zsh-yours
VARS=$CONF/user/vars.lua
mkdir -p "$CONF/user"
fake_zsh() { printf '#!/bin/sh\n' > "$TMP/bin/zsh"; chmod +x "$TMP/bin/zsh"; }
fake_zsh
( export PATH=$TMP/bin:$PATH
  printf 'return {\n  terminal    = "ghostty",\n  browser     = "x",\n}\n' > "$VARS"
  rm -rf "$XDG_CONFIG_HOME/foot" "$XDG_CONFIG_HOME/starship.toml" "$HOME/.zshrc"
  : > "$TMP/root.log"; migrate
  expect "Super + Return: ghostty becomes foot" "$MIGRATION_STATUS $(grep -c '"foot",' "$VARS")" "0 1"
  expect "starship settings brought, foot's no longer" "$([[ -e $XDG_CONFIG_HOME/foot ]] && echo foot) $([[ -f $XDG_CONFIG_HOME/starship.toml ]] && echo starship)" " starship"
  expect "a ~/.zshrc that sources the defaults" "$(grep -cxF 'source /usr/share/archelon/zshrc' "$HOME/.zshrc")" 1
  printf 'return {\n  terminal    = "kitty",\n}\n' > "$VARS"
  printf 'alias x=y\n' > "$HOME/.zshrc"
  echo mine > "$XDG_CONFIG_HOME/starship.toml"
  migrate
  expect "your terminal, starship settings and ~/.zshrc kept" "$MIGRATION_STATUS $(grep -c kitty "$VARS") $(cat "$XDG_CONFIG_HOME/starship.toml") $(head -1 "$HOME/.zshrc" | grep -c archelon) $(grep -c 'alias x=y' "$HOME/.zshrc")" "0 1 mine 1 1"
  migrate
  expect "second run: the line isn't doubled" "$MIGRATION_STATUS $(grep -c 'archelon/zshrc' "$HOME/.zshrc")" "0 1"
)
rm -f "$TMP/bin/zsh" "$HOME/.zshrc"

echo "== 1796942636-neovim-config"
W=1796942636-neovim-config
NV=$XDG_CONFIG_HOME/nvim
DMS=$XDG_CONFIG_HOME/dms/settings.json
nvim_reset() { rm -rf "$NV" "$TMP/dotfiles"; mkdir -p "${DMS%/*}"; echo '{"a":1}' > "$DMS"; }
nvim_reset
migrate
expect "no ~/.config/nvim: Archelon's config, the same as the repo's" \
  "$MIGRATION_STATUS $(diff -r "$ARCHELON_ROOT/nvim" "$NV" >/dev/null && echo same)" "0 same"
expect "the shell's Neovim colours turned on, other settings kept" \
  "$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["matugenTemplateNeovim"], d["a"])' "$DMS")" "True 1"
echo '-- mine' >> "$NV/init.lua"
migrate
expect "second run: your edits kept" "$MIGRATION_STATUS $(tail -1 "$NV/init.lua")" "0 -- mine"
nvim_reset; echo '{"matugenTemplateNeovim": false}' > "$DMS"
mkdir -p "$NV/colors" "$NV/lua/lualine/themes"
echo shell > "$NV/colors/dms.lua"; echo shell > "$NV/lua/lualine/themes/dms.lua"
migrate
expect "only the shell's colours there: config added, colours kept, Neovim colours left off" \
  "$MIGRATION_STATUS $([[ -f $NV/init.lua ]] && echo init) $(cat "$NV/colors/dms.lua") $(grep -c false "$DMS")" "0 init shell 1"
nvim_reset; mkdir -p "$NV"; echo 'set number' > "$NV/init.vim"
migrate
expect "your own config (init.vim): left alone" "$MIGRATION_STATUS $(ls "$NV" | flat) $(grep -c Neovim "$DMS")" "0 init.vim 0"
nvim_reset; mkdir -p "$TMP/dotfiles"; ln -s "$TMP/dotfiles" "$NV"
migrate
expect "a link to your dotfiles, even empty: left alone" "$MIGRATION_STATUS $(ls -A "$TMP/dotfiles" | wc -l | tr -d ' ')" "0 0"
nvim_reset
DRY_RUN=1 run_migration "$W" >>"$TMP/out2" 2>&1
expect "--dry-run: nothing written" "$([[ -e $NV ]] && echo written || echo none)" none
nvim_reset

echo "== 1796989405-modern-windows"
W=1796989405-modern-windows
U=$XDG_CONFIG_HOME/hypr/user
rm -rf "$U" "$XDG_CONFIG_HOME/ghostty" "$XDG_CONFIG_HOME/archelon-backup"; mkdir -p "$U"
# The shipped files come from the release tags (a shallow CI checkout has none: skipped).
if git -C "$ARCHELON_ROOT" rev-parse -q --verify v0.14.0 >/dev/null; then
git -C "$ARCHELON_ROOT" show v0.12.0:config/hypr/user/classic.lua > "$U/classic.lua"
git -C "$ARCHELON_ROOT" show v0.14.0:config/hypr/user/look.lua > "$U/look.lua"
{ git -C "$ARCHELON_ROOT" show v0.14.0:config/hypr/user/overrides.lua; echo '-- mine'; } > "$U/overrides.lua"
migrate
expect "shipped and unedited: the new ones" "$MIGRATION_STATUS $(cmp -s "$U/classic.lua" "$ARCHELON_ROOT/config/hypr/user/classic.lua" && echo classic) $(cmp -s "$U/look.lua" "$ARCHELON_ROOT/config/hypr/user/look.lua" && echo look)" "0 classic look"
expect "  the old ones copied first" "$(find "$XDG_CONFIG_HOME/archelon-backup" -name '*.lua' | wc -l | tr -d ' ')" 2
expect "yours edited: kept" "$(tail -1 "$U/overrides.lua")" "-- mine"
else
  migrate
fi
expect "Ghostty's settings, when there were none" "$(grep -c '^theme = dankcolors' "$XDG_CONFIG_HOME/ghostty/config")" 1
printf 'return {\n  terminal    = "foot",\n}\n' > "$U/vars.lua"; migrate
expect "Super + Return: archelon-terminal, where it was Archelon's foot" "$(grep -c '^  terminal    = "archelon-terminal",' "$U/vars.lua")" 1
printf 'return {\n  terminal    = "kitty",\n}\n' > "$U/vars.lua"; migrate
expect "  your own terminal: kept" "$(grep -c '"kitty"' "$U/vars.lua")" 1
echo 'font-size = 20' > "$XDG_CONFIG_HOME/ghostty/config"
migrate
expect "yours: kept" "$MIGRATION_STATUS $(cat "$XDG_CONFIG_HOME/ghostty/config")" "0 font-size = 20"
rm -rf "$U" "$XDG_CONFIG_HOME/ghostty" "$XDG_CONFIG_HOME/archelon-backup"

echo "== 1797200000-ghostty-only"
W=1797200000-ghostty-only
# pacman -Q answers from $TMP/installed; everything else it is asked is logged.
printf '#!/bin/sh\nif [ "$1" = -Q ]; then grep -qx "$2" "%s/installed"; exit; fi\necho "pacman $*" >> "%s/pacman.log"\n' "$TMP" "$TMP" > "$TMP/bin/pacman"
chmod +x "$TMP/bin/pacman"
( export PATH=$TMP/bin:$PATH
  printf 'ghostty\nfoot\n' > "$TMP/installed"; : > "$TMP/pacman.log"; rm -f "$XDG_CONFIG_HOME/archelon/terminal"
  migrate
  expect "foot uninstalled, Ghostty kept" "$MIGRATION_STATUS $(cat "$TMP/pacman.log")" "0 pacman -Rns --noconfirm foot"
  mkdir -p "$XDG_CONFIG_HOME/archelon"; echo foot > "$XDG_CONFIG_HOME/archelon/terminal"; : > "$TMP/pacman.log"
  migrate
  expect "foot chosen yourself: kept" "$MIGRATION_STATUS $(wc -l < "$TMP/pacman.log" | tr -d ' ')" "0 0"
  rm -f "$XDG_CONFIG_HOME/archelon/terminal"; printf 'foot\n' > "$TMP/installed"; : > "$TMP/pacman.log"
  migrate
  expect "no Ghostty: installed, foot left until it is there" "$MIGRATION_STATUS $(flat < "$TMP/pacman.log")" "0 pacman -S --needed --noconfirm ghostty"
)
rm -f "$TMP/bin/pacman" "$TMP/installed" "$TMP/pacman.log"

echo "== 1797200001-ghostty-only-yours"
W=1797200001-ghostty-only-yours
G=$XDG_CONFIG_HOME/ghostty/config
mkdir -p "${G%/*}"
git -C "$ARCHELON_ROOT" show 36448e4:config/ghostty/config > "$G" 2>/dev/null || cp "$ARCHELON_ROOT/config/ghostty/config" "$G"
migrate
expect "shipped and unedited: the new one, with prompt jumps" "$MIGRATION_STATUS $(cmp -s "$G" "$ARCHELON_ROOT/config/ghostty/config" && echo new) $(grep -c jump_to_prompt "$G")" "0 new 2"
echo 'font-size = 20' > "$G"
migrate
expect "yours: kept" "$MIGRATION_STATUS $(cat "$G")" "0 font-size = 20"
rm -rf "$XDG_CONFIG_HOME/ghostty" "$XDG_CONFIG_HOME/archelon-backup"

echo "== 1796989406-titlebars-libraries"
W=1796989406-titlebars-libraries
# The repo's classic.lua as it was before titlebars checked the library versions.
pre_libs() {
  python3 - "$ARCHELON_ROOT/config/hypr/user/classic.lua" "$CONF/user/classic.lua" <<'PY2'
import re, sys
s = open(sys.argv[1]).read()
s = re.sub(r"-- Hyprland also refuses a plugin.*?\n(function M\.plugin_path\(\))", r"\1", s, flags=re.S)
s = s.replace("  return (read(path) ~= nil and fresh(path)) and path or nil, path", "  return read(path) ~= nil and path or nil, path")
s = s.replace('/hyprbars-8.so"', '/hyprbars-7.so"')
open(sys.argv[2], "w").write(s)
PY2
}
reset_conf
pre_libs
migrate
expect "an old classic.lua: as the repo's" "$MIGRATION_STATUS $(cmp -s "$CONF/user/classic.lua" "$ARCHELON_ROOT/config/hypr/user/classic.lua" && echo same)" "0 same"
migrate
expect "  second run: nothing doubled" "$MIGRATION_STATUS $(grep -c '^function M.libs()' "$CONF/user/classic.lua")" "0 1"
reset_conf
pre_libs
sed -i 's/^M.OWN_TITLEBARS = .*/M.OWN_TITLEBARS = { "^mine$" }/' "$CONF/user/classic.lua"
migrate
expect "  your own edits elsewhere: kept, the check added" "$MIGRATION_STATUS $(grep -c '"^mine\$"' "$CONF/user/classic.lua") $(grep -c 'fresh(path)) and path' "$CONF/user/classic.lua")" "0 1 1"
reset_conf
pre_libs
sed -i 's/^  return read(path) ~= nil and path or nil, path$/  return path/' "$CONF/user/classic.lua"
cp "$CONF/user/classic.lua" "$TMP/classic-mine.lua"
migrate
expect "  plugin_path rewritten by you: left alone" "$MIGRATION_STATUS $(cmp -s "$CONF/user/classic.lua" "$TMP/classic-mine.lua" && echo same)" "0 same"
reset_conf

echo "== 1796942635-commandslate"
W=1796942635-commandslate
# The machine's own agents (/usr/bin/codex, ~/.local/bin/claude...) stay out of sight:
# here an agent is installed when the test puts it in the temp home.
# shellcheck disable=SC2329  # called by the migrations run_migration sources
has_cmd() { case $1 in claude|codex|grok|agy) [[ -x $HOME/.local/bin/$1 ]] ;; *) command -v "$1" >/dev/null 2>&1 ;; esac; }
PENDING=$XDG_STATE_HOME/archelon/commandslate-pending
CS_DATA=$HOME/.local/share/commandslate
fake_uname() { printf '#!/bin/sh\n[ "$1" = -m ] && { echo %s; exit 0; }\n[ "$1" = -s ] && { echo Linux; exit 0; }\nexec /usr/bin/uname "$@"\n' "$1" > "$TMP/bin/uname"; chmod +x "$TMP/bin/uname"; }
# (PATH already starts with $TMP/bin, where the fakes go.) Not in a subshell, so failures count.
{ rm -rf "$PENDING" "$CS_DATA" "$HOME/.local/bin/claude"
  fake_uname x86_64
  migrate
  expect "no AI tools: nothing to install later" "$MIGRATION_STATUS $([[ -e $PENDING ]] && echo pending || echo none)" "0 none"
  mkdir -p "$HOME/.local/bin"; printf '#!/bin/sh\n' > "$HOME/.local/bin/claude"; chmod +x "$HOME/.local/bin/claude"
  migrate
  expect "x86_64 with Claude Code: installs at the next login" "$MIGRATION_STATUS $([[ -e $PENDING ]] && echo pending)" "0 pending"
  rm -f "$PENDING"; fake_uname aarch64
  migrate
  expect "ARM (no Linux build): nothing" "$MIGRATION_STATUS $([[ -e $PENDING ]] && echo pending || echo none)" "0 none"
  fake_uname x86_64
  mkdir -p "$HOME/.local/share/archelon/apps"; printf '#!/bin/sh\n' > "$HOME/.local/share/archelon/apps/CommandSlate.AppImage"
  chmod +x "$HOME/.local/share/archelon/apps/CommandSlate.AppImage"
  mkdir -p "$CS_DATA"; echo '{"workspacesRoot": "/mine"}' > "$CS_DATA/settings.json"
  migrate
  expect "installed: set up, your workspace folder kept, the Archelon theme on" \
    "$MIGRATION_STATUS $(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["workspacesRoot"], d["themeId"])' "$CS_DATA/settings.json")" \
    "0 /mine custom.archelon"
  expect "installed: the theme plugin and the shell's hook written" \
    "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["contributes"]["themes"])' "$CS_DATA/plugins/theme-archelon/plugin.json") $(grep -c 'archelon-commandslate theme' "$XDG_CONFIG_HOME/matugen/dms/configs/commandslate.toml")" \
    "['archelon'] 1"
  expect "a theme CommandSlate accepts: id, name, dark, tokens" \
    "$(python3 -c 'import json,sys; t=json.load(open(sys.argv[1])); print(t["id"], t["name"], type(t["dark"]).__name__, t["basedOn"], t["tokens"]["primary"])' "$CS_DATA/plugins/theme-archelon/themes/archelon.json")" \
    "archelon Archelon bool carbon #0ea5e9"
  [[ -f $CS_DATA/settings.json ]] || tail -5 "$TMP/out2" | sed 's/^/        /'
  rm -rf "$CS_DATA" "$HOME/.local/share/archelon/apps" "$HOME/.local/bin/claude" "$TMP/bin/uname" "$HOME/Developer"
}

# shellcheck disable=SC2329  # as above: common.sh's own again
has_cmd() { command -v "$1" >/dev/null 2>&1; }

echo "== archelon-commandslate"
CS=$ARCHELON_ROOT/system/usr/local/bin/archelon-commandslate
{ fake_uname aarch64
  out=$("$CS" install --if-online 2>&1); st=$?
  expect "install --if-online, no build for this machine: succeeds, does nothing" "$st $(grep -c skipped <<<"$out")" "0 1"
  "$CS" install >/dev/null 2>&1; st=$?
  expect "install, no build for this machine: fails" "$st" 1
  fake_uname x86_64
  printf '#!/bin/sh\nexit 6\n' > "$TMP/bin/curl"; chmod +x "$TMP/bin/curl"
  out=$("$CS" install --if-online 2>&1); st=$?
  expect "install --if-online, offline: succeeds, does nothing" "$st $(grep -c offline <<<"$out") $([[ -e $HOME/.local/share/archelon/apps ]] && echo files || echo none)" "0 1 none"
  # A feed served from the temp folder: a good AppImage, then one whose checksum is wrong.
  mkdir -p "$TMP/feed"; printf '#!/bin/sh\necho app "$@"\n' > "$TMP/feed/CommandSlate-9.9.9-x86_64.AppImage"
  sha=$(python3 -c 'import base64,hashlib,sys; print(base64.b64encode(hashlib.sha512(open(sys.argv[1],"rb").read()).digest()).decode())' "$TMP/feed/CommandSlate-9.9.9-x86_64.AppImage")
  size=$(wc -c < "$TMP/feed/CommandSlate-9.9.9-x86_64.AppImage" | tr -d ' ')
  feed() { printf 'version: 9.9.9\nfiles:\n  - url: CommandSlate-9.9.9-x86_64.AppImage\n    sha512: %s\n    size: %s\n  - url: CommandSlate-9.9.9-amd64.deb\n    sha512: x\n    size: 1\npath: CommandSlate-9.9.9-x86_64.AppImage\n' "$1" "$size" > "$TMP/feed/latest-linux.yml"; }
  cat > "$TMP/bin/curl" <<EOF
#!/bin/sh
out= url=
while [ \$# -gt 0 ]; do
  case \$1 in -o) out=\$2; shift ;; http*) url=\$1 ;; esac
  shift
done
f=$TMP/feed/\${url##*/}
[ -f "\$f" ] || exit 22
[ -z "\$out" ] || cp "\$f" "\$out"
EOF
  feed "AAAA"
  ARCHELON_COMMANDSLATE_FEED=https://feed.test "$CS" install >/dev/null 2>&1; st=$?
  expect "a download that doesn't match the feed's SHA-512: refused, nothing installed" \
    "$st $([[ -e $HOME/.local/share/archelon/apps/CommandSlate.AppImage ]] && echo installed || echo none) $(ls -A "$HOME/.local/share/archelon/apps" | wc -l | tr -d ' ')" "1 none 0"
  feed "$sha"
  out=$(ARCHELON_COMMANDSLATE_FEED=https://feed.test "$CS" install 2>&1); st=$?
  ((st == 0)) || tail -5 <<<"$out" | sed 's/^/        /'
  expect "install: the AppImage, the command, the launcher entry, set up" \
    "$st $("$HOME/.local/bin/commandslate" x) $(grep -c '^StartupWMClass=commandslate-react$' "$HOME/.local/share/applications/commandslate-react.desktop") $(cat "$HOME/.local/share/archelon/apps/CommandSlate.version") $([[ -f $HOME/.local/share/commandslate/plugins/theme-archelon/themes/archelon.json ]] && echo themed)" \
    "0 app x 1 9.9.9 themed"
  out=$(ARCHELON_COMMANDSLATE_FEED=https://feed.test "$CS" install 2>&1); st=$?
  expect "install again: already installed, nothing downloaded" "$st $(grep -c 'already installed (9.9.9)' <<<"$out")" "0 1"
  echo https://feed.test > "$HOME/.local/share/archelon/apps/CommandSlate.feed"
  expect "the feed it came from: recorded" "$(cat "$HOME/.local/share/archelon/apps/CommandSlate.feed")" "https://feed.test"
  # One from the old feed (no CommandSlate.feed, an older version): replaced, data kept.
  rm -f "$HOME/.local/share/archelon/apps/CommandSlate.feed"; echo 0.4.20 > "$HOME/.local/share/archelon/apps/CommandSlate.version"
  touch "$HOME/.local/share/commandslate/threads.db"
  expect "status: one from an old feed says so" \
    "$(ARCHELON_COMMANDSLATE_FEED=https://feed.test "$CS" status | grep -c '^from an old feed')" "1"
  W=1797210000-commandslate-feed; rm -f "$PENDING"
  ARCHELON_COMMANDSLATE_FEED=https://feed.test migrate
  expect "1797210000-commandslate-feed: one from an old feed moves at the next login" \
    "$MIGRATION_STATUS $([[ -e $PENDING ]] && echo pending)" "0 pending"
  out=$(ARCHELON_COMMANDSLATE_FEED=https://feed.test "$CS" install --if-online 2>&1); st=$?
  expect "install --if-online, from an old feed: replaced with the feed's build, your data kept" \
    "$st $(grep -c 'from a feed that.s gone' <<<"$out") $(cat "$HOME/.local/share/archelon/apps/CommandSlate.version") $(cat "$HOME/.local/share/archelon/apps/CommandSlate.feed") $([[ -f $HOME/.local/share/commandslate/threads.db ]] && echo kept)" \
    "0 1 9.9.9 https://feed.test kept"
  rm -f "$PENDING"
  ARCHELON_COMMANDSLATE_FEED=https://feed.test migrate
  expect "1797210000-commandslate-feed: on the current feed, nothing to do" \
    "$MIGRATION_STATUS $([[ -e $PENDING ]] && echo pending || echo none)" "0 none"
  W=1796942635-commandslate
  mkdir -p "$HOME/.local/share/icons/hicolor/128x128/apps"
  touch "$HOME/.local/share/icons/hicolor/128x128/apps/commandslate-react.png" "$HOME/.local/share/commandslate/threads.db"
  out=$("$CS" remove 2>&1); st=$?
  expect "remove: the app, command, launcher entry, icons and theme hook go" \
    "$st $(ls "$HOME/.local/share/archelon/apps" "$HOME/.local/bin/commandslate" "$HOME/.local/share/applications/commandslate-react.desktop" \
            "$HOME/.local/share/icons/hicolor/128x128/apps/commandslate-react.png" "$XDG_CONFIG_HOME/matugen/dms/configs/commandslate.toml" 2>/dev/null | wc -l | tr -d ' ')" "0 0"
  expect "...your data and settings stay" \
    "$(ls "$HOME/.local/share/commandslate/threads.db" "$HOME/.local/share/commandslate/settings.json" "$HOME/.local/share/commandslate/plugins/theme-archelon/plugin.json" 2>/dev/null | wc -l | tr -d ' ')" "3"
  out=$("$CS" remove 2>&1); st=$?
  expect "remove again: not installed, still fine" "$st $out" "0 archelon-commandslate: not installed"
  rm -rf "$TMP/bin/curl" "$TMP/bin/uname" "$TMP/feed" "$HOME/.local/share/archelon/apps" "$HOME/.local/bin/commandslate" \
    "$HOME/.local/share/applications" "$HOME/.local/share/commandslate" "$HOME/Developer"
}

# ---- surviving interruption and failure ---------------------------------------------
LOCK=$XDG_STATE_HOME/archelon/update.pid
USTATE=$XDG_STATE_HOME/archelon/update-state
printf '#!/bin/sh\nprintf "%%s|" "$@" >> "%s/notify.log"; echo >> "%s/notify.log"\n' "$TMP" "$TMP" > "$TMP/bin/notify-send"
chmod +x "$TMP/bin/notify-send"
bgupdate() { PATH=$TMP/bin:$PATH update --background; }
notes() { wc -l < "$TMP/notify.log" 2>/dev/null | tr -d ' ' || echo 0; }
age_state() { sed -i "s/^time=.*/time=$(($(date +%s) - 7 * 3600))/" "$USTATE"; }
: > "$TMP/notify.log"

echo "== a failure is recorded, reported once, and not retried every hour"
fixture four
mig 1700000250-broken 'echo broken >> "$RAN"' 'false'
bgupdate; st=$?
json=$(upd --status)
expect "fails" "$st $(flat < "$RAN")" "1 early a b broken"
expect "--status: unfinished, and why" "$(field "$json" unfinished) $(field "$json" needed) $(field "$json" error | grep -c 'migration 1700000250-broken failed')" "True True 1"
expect "the timer's run notifies once" "$(notes) $(grep -c "couldn't finish updating" "$TMP/notify.log")" "1 1"
bgupdate; st=$?
expect "the next hour, same commit: waits, runs nothing" "$st $(flat < "$RAN")" "0 early a b broken"
expect "still unfinished" "$(field "$(upd --status)" unfinished)" True
age_state; bgupdate; st=$?
expect "six hours on: tries again" "$st $(flat < "$RAN")" "1 early a b broken broken"
expect "same reason: no second notification" "$(notes)" 1
update; st=$?
expect "by hand: tries at once, no notification" "$st $(grep -c broken "$RAN") $(notes)" "1 3 1"
mig 1700000250-broken 'echo fixed >> "$RAN"'
age_state; bgupdate; st=$?
json=$(upd --status)
expect "fixed: finishes, the rest run" "$st $(flat < "$RAN")" "0 early a b broken broken broken fixed c"
expect "says it's updated after saying it couldn't" "$(notes) $(tail -1 "$TMP/notify.log" | grep -c 'Archelon updated')" "2 1"
expect "--status: finished, no error" "$(field "$json" unfinished) $(field "$json" error | wc -c | tr -d ' ') $([[ -e $USTATE ]] && echo left || echo gone)" "False 1 gone"
expect "a dry run leaves no state" "$(update --dry-run; [[ -e $USTATE ]] && echo left || echo none)" none

echo "== killed (kill -9): mid-migration, and after one but before its record"
fixture five
mig 1700000250-killed 'echo start >> "$RAN"' \
  'if [[ -e $RAN.kill ]]; then rm -f "$RAN.kill"; kill -9 "$(cat "$XDG_STATE_HOME/archelon/update.pid")" "$BASHPID"; fi' 'echo end >> "$RAN"'
touch "$RAN.kill"; update; st=$?
json=$(upd --status)
expect "killed mid-migration" "$st $(flat < "$RAN")" "137 early a b start"
expect "--status: unfinished, interrupted" "$(field "$json" unfinished) $(field "$json" error)" "True the last update was interrupted before it finished"
expect "not recorded" "$(migration_done 1700000250-killed && echo yes || echo no)" no
update; st=$?
expect "the next run runs it again, then the rest" "$st $(flat < "$RAN")" "0 early a b start start end c"
expect "and it's finished" "$(field "$(upd --status)" unfinished)" False
fixture six
mig 1700000250-done 'echo done >> "$RAN"' \
  'if [[ -e $RAN.kill ]]; then rm -f "$RAN.kill"; kill -9 "$(cat "$XDG_STATE_HOME/archelon/update.pid")"; sleep 1; fi'
touch "$RAN.kill"; update; st=$?
expect "killed after the migration finished, before its record" "$st $(flat < "$RAN") $(migration_done 1700000250-done && echo yes || echo no)" "137 early a b done no"
update; st=$?
expect "it runs again (why every migration must be safe twice), then the rest" "$st $(flat < "$RAN")" "0 early a b done done c"

echo "== root files are written next to the target and renamed over it"
SELF=$ARCHELON_SELF
mkdir -p "${SELF%/*}"; echo 'old updater' > "$SELF"
# A root shell whose install writes half the file and then the power goes.
mkdir -p "$TMP/killbin"
cat > "$TMP/killbin/install" <<EOF
#!/bin/sh
for a; do last=\$a; done
head -c 100 "\$2" > "\$last"
kill -9 "\$(cat "$LOCK")" "\$PPID"
EOF
chmod +x "$TMP/killbin/install"
printf '#!/bin/sh\necho "$*" >> "%s/root.log"\ncase " $* " in *" /usr/"*|*" /etc/"*) exit 0 ;; esac\nPATH=%s/killbin:$PATH exec "$@"\n' "$TMP" "$TMP" > "$TMP/bin/kill-sudo"
chmod +x "$TMP/bin/kill-sudo"
fixture seven
ARCHELON_SUDO=$TMP/bin/kill-sudo update; st=$?
expect "killed while installing the updater: the old one is whole" "$st $(cat "$SELF")" "137 old updater"
: > "$TMP/root.log"; sed -i 's/^VERSION=.*/VERSION="0.0.1"/' "$ARCHELON_OS_RELEASE"
update; st=$?
expect "the next run installs it, nothing left beside it" \
  "$st $(cmp -s "$SELF" "$ARCHELON_ROOT/system/usr/local/bin/archelon-update" && echo same) $(ls "${SELF%/*}" | flat)" "0 same archelon-update"
expect "os-release too: written by rename" "$(grep -c "install -Dm644 .* $ARCHELON_OS_RELEASE\$" "$TMP/root.log") $(grep -c '^VERSION=' "$ARCHELON_OS_RELEASE")" "1 1"

echo "== Archelon Shell is swapped in, never removed first"
SD=$ARCHELON_SHELL_DEST
old_shell() { rm -rf "$SD" "$SD".archelon-*; mkdir -p "$SD"; echo old > "$SD/shell.qml"; rm -f "$XDG_STATE_HOME/archelon/shell.key"; }
new_shell() { if cmp -s "$SD/shell.qml" "$ARCHELON_ROOT/shell/src/shell.qml"; then echo new; else cat "$SD/shell.qml" 2>/dev/null || echo missing; fi; }
leftovers() { ls -d "$SD".archelon-* 2>/dev/null | wc -l | tr -d ' '; }
fixture eight
old_shell; update; st=$?
expect "rebuilt and swapped in, nothing left beside it" "$st $(new_shell) $(leftovers) $([[ -s $XDG_STATE_HOME/archelon/shell.key ]] && echo key)" "0 new 0 key"
cat > "$TMP/killbin/cp" <<EOF
#!/bin/sh
for a; do last=\$a; done
/bin/cp "\$@" && rm -f "\$last/shell.qml"
kill -9 "\$(cat "$LOCK")" "\$PPID"
EOF
chmod +x "$TMP/killbin/cp"
old_shell; ARCHELON_SUDO=$TMP/bin/kill-sudo update; st=$?
expect "killed during the copy: the old shell is untouched" "$st $(new_shell)" "137 old"
update; st=$?
expect "the next run rebuilds it and clears the half copy" "$st $(new_shell) $(leftovers)" "0 new 0"
rm -f "$TMP/killbin/cp"
# Where mv can't swap in one step: killed between moving the old one aside and the new one in.
cat > "$TMP/killbin/mv" <<EOF
#!/bin/sh
case " \$* " in *" --exchange "*) exit 1 ;; esac
/bin/mv "\$@" || exit
case "\$*" in *"$SD $SD.archelon-old") if [ -e "$TMP/mvkill" ]; then rm -f "$TMP/mvkill"; kill -9 "\$(cat "$LOCK")" "\$PPID"; fi ;; esac
exit 0
EOF
chmod +x "$TMP/killbin/mv"
touch "$TMP/mvkill"
old_shell; ARCHELON_SUDO=$TMP/bin/kill-sudo update; st=$?
expect "killed between the two renames: no shell, the old one aside" "$st $(new_shell) $(leftovers)" "137 missing 2"
printf '#!/bin/sh\necho "$*" >> "%s/root.log"\ncase "$*" in *archelon-new*) exit 1 ;; esac\nexec "$@"\n' "$TMP" > "$TMP/bin/nocopy-sudo"
chmod +x "$TMP/bin/nocopy-sudo"
ARCHELON_SUDO=$TMP/bin/nocopy-sudo update; st=$?
expect "the next run puts the old one back first, even when the new one can't go in" \
  "$st $(new_shell) $(grep -c 'keeping the one installed' "$TMP/out") $([[ -e $XDG_STATE_HOME/archelon/shell.key ]] && echo key || echo nokey)" "0 old 1 nokey"
ARCHELON_SUDO=$TMP/bin/kill-sudo update; st=$?
expect "and the fallback (two renames) installs the new one when not cut off" "$st $(new_shell) $(leftovers)" "0 new 0"
cat > "$TMP/killbin/mv" <<EOF
#!/bin/sh
case " \$* " in *" --exchange "*|*" $SD.archelon-new $SD ") exit 1 ;; esac
exec /bin/mv "\$@"
EOF
old_shell; ARCHELON_SUDO=$TMP/bin/kill-sudo update; st=$?
expect "the new one can't be renamed in: the old one goes straight back" "$st $(new_shell) $(grep -c 'keeping the one installed' "$TMP/out")" "0 old 1"
rm -f "$TMP/killbin/mv"

echo "== a pacman cut off: its lock goes when nothing uses it"
fixture nine
printf '#!/bin/sh\n[ -e "%s/db.lck" ] && { echo "unable to lock database" >&2; exit 1; }\necho "$*" >> "%s/pacman.log"\n' "$TMP" "$TMP" > "$TMP/bin/pacman"
chmod +x "$TMP/bin/pacman"
touch "$TMP/db.lck"
# Nothing using the database, whatever runs on this machine (CI runners have packagekitd).
mkdir -p "$TMP/idlebin"
printf '#!/bin/sh\nexit 1\n' > "$TMP/idlebin/pgrep"; cp "$TMP/idlebin/pgrep" "$TMP/idlebin/sudo"
chmod +x "$TMP/idlebin/pgrep" "$TMP/idlebin/sudo"
PACMAN_DB_LOCK=$TMP/db.lck PATH=$TMP/idlebin:$TMP/bin:$PATH "$ARCHELON_ROOT/system/usr/local/bin/archelon-update" --no-pull </dev/null >"$TMP/out" 2>&1; st=$?
expect "stale lock removed, pacman -Syu runs" "$st $([[ -e $TMP/db.lck ]] && echo locked || echo free) $(grep -c -- '-Syu --noconfirm' "$TMP/pacman.log")" "0 free 1"
rm -f "$TMP/bin/pacman"

echo "== your desktop settings are copied before your fixes; --restore-config"
BK=$XDG_STATE_HOME/archelon/backups
rm -rf "$BK" "$CONF" "$XDG_CONFIG_HOME/dms"
mkdir -p "$CONF/user" "$XDG_CONFIG_HOME/dms"
echo mine > "$CONF/user/x.lua"; echo '{"a":1}' > "$XDG_CONFIG_HOME/dms/settings.json"
fixture ten
rm -f "$MIGRATIONS_DIR"/*.sh
mig 1700000500-sys '# scope: system' 'true'
update
expect "only system fixes: no copy" "$(ls "$BK" 2>/dev/null | wc -l | tr -d ' ')" 0
mig 1700000600-edit 'echo changed > "$XDG_CONFIG_HOME/hypr/user/x.lua"; echo new > "$XDG_CONFIG_HOME/hypr/added"; echo "{}" > "$XDG_CONFIG_HOME/dms/settings.json"'
update; st=$?
expect "a copy before the fix, named after it" "$st $(ls "$BK" | sed 's/^[0-9]*-[0-9]*-//')" "0 before-1700000600-edit.tar.gz"
expect "the fix ran" "$(cat "$CONF/user/x.lua")" changed
out=$(upd --restore-config)
expect "--restore-config lists it" "$(grep -c 'before-1700000600-edit$' <<<"$out")" 1
upd --restore-config latest >"$TMP/out" 2>&1; st=$?
expect "latest put back: changed files back, added file gone, shell settings back" \
  "$st $(cat "$CONF/user/x.lua") $([[ -e $CONF/added ]] && echo added || echo gone) $(cat "$XDG_CONFIG_HOME/dms/settings.json")" '0 mine gone {"a":1}'
undo=$(sed -n 's/.*restore-config \([^ ]*-before-restore\) undoes.*/\1/p' "$TMP/out")
upd --restore-config "$undo" >/dev/null 2>&1
expect "and the restore can be undone" "$(cat "$CONF/user/x.lua") $(cat "$CONF/added" 2>/dev/null)" "changed new"
expect "no leftovers in ~/.config" "$(ls -A "$XDG_CONFIG_HOME" | grep -c "^\.[a-z]*\.archelon-\|^\.archelon-")" 0
upd --restore-config nope >/dev/null 2>&1; st=$?
expect "an unknown name: fails, changes nothing" "$st $(cat "$CONF/user/x.lua")" "1 changed"
for i in 1 2 3 4 5 6; do touch "$BK/2000010$i-000000-before-old.tar.gz"; done
mig 1700000700-edit2 'true'
update
expect "the newest five kept" "$(ls "$BK" | wc -l | tr -d ' ') $(ls "$BK" | grep -c '^2000')" "5 1"

echo "== 1796989409-hover-needs-build-8"
W=1796989409-hover-needs-build-8
PREV_MIG=$MIGRATIONS_DIR; export MIGRATIONS_DIR=$ARCHELON_ROOT/migrations
CL=$XDG_CONFIG_HOME/hypr/user/classic.lua
mkdir -p "${CL%/*}"
git -C "$ARCHELON_ROOT" show v0.14.1:config/hypr/user/classic.lua > "$CL" 2>/dev/null || cp "$ARCHELON_ROOT/config/hypr/user/classic.lua" "$CL"
# The classic.lua the hover keys came in with: set whatever build is loaded.
python3 - "$CL" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
i = s.index("function M.loaded_build()") if "function M.loaded_build()" in s else -1
if i >= 0:   # the repo's own copy (no v0.14.1 tag here): make it the old one
    s = s.replace("  if (M.loaded_build() or 0) >= 8 then", "  if true then")
    a = s.index("-- Which archelon-titlebars build"); b = s.index("-- The theme's colours")
    s = s[:a] + s[b:]
    s = s.replace("  if true then\n    pcall(hl.config, { plugin = { hyprbars = {\n      button_hover_color = \"rgba(\" .. c.text .. \"24)\",\n      close_hover_color = \"rgb(e5484d)\",\n    } } })\n  end\n",
                  "  pcall(hl.config, { plugin = { hyprbars = {\n    button_hover_color = \"rgba(\" .. c.text .. \"24)\",\n    close_hover_color = \"rgb(e5484d)\",\n  } } })\n")
open(p, "w").write(s)
PY
migrate
expect "the hover keys wait for a build 8 that is loaded" \
  "$MIGRATION_STATUS $(grep -c 'function M.loaded_build' "$CL") $(grep -c 'if (M.loaded_build() or 0) >= 8 then' "$CL")" "0 1 1"
cp "$CL" "$TMP/classic.once"
migrate
expect "second run: nothing changes" "$(cmp -s "$CL" "$TMP/classic.once" && echo same)" "same"
printf -- '-- mine\nbutton_hover_color = 1\n' > "$CL"
migrate
expect "a classic.lua without those lines: left alone" "$MIGRATION_STATUS $(head -1 "$CL")" "0 -- mine"
rm -f "$CL" "$TMP/classic.once"; export MIGRATIONS_DIR=$PREV_MIG

echo "== 1797180000-cosmic-files-system"
G=1797180000-cosmic-files-system
PREV_MIG=$MIGRATIONS_DIR; export MIGRATIONS_DIR=$ARCHELON_ROOT/migrations
mkdir -p "$TMP/cf-bin" "$TMP/cf-apps"
touch "$TMP/cf-bin/archelon-files" "$TMP/cf-bin/archelon-file-picker" "$TMP/cf-apps/org.archelon.Files.desktop"
: > "$TMP/root.log"
ARCHELON_BIN=$TMP/cf-bin ARCHELON_APPS=$TMP/cf-apps run_migration $G >>"$TMP/out2" 2>&1
expect "is a system migration" "$(migration_scope $G)" system
expect "archelon-files and its launcher entry go, the file picker stays" \
  "$MIGRATION_STATUS $(grep -c "^rm -f $TMP/cf-bin/archelon-files $TMP/cf-apps/org.archelon.Files.desktop$" "$TMP/root.log") $(grep -c 'archelon-file-picker\|files-op' "$TMP/root.log")" "0 1 0"
rm -rf "$TMP/cf-bin" "$TMP/cf-apps"; export MIGRATIONS_DIR=$PREV_MIG

echo "== 1797180001-cosmic-files"
W=1797180001-cosmic-files
PREV_MIG=$MIGRATIONS_DIR; export MIGRATIONS_DIR=$ARCHELON_ROOT/migrations
VARS=$XDG_CONFIG_HOME/hypr/user/vars.lua
SESSION=$XDG_STATE_HOME/dms/session.json
mkdir -p "${VARS%/*}" "${SESSION%/*}"
# xdg-mime: the folder default in a file, each change written down.
cat > "$TMP/bin/xdg-mime" <<EOF
#!/bin/sh
case \$1 in
  query) cat "$TMP/mime" ;;
  default) echo "\$2" > "$TMP/mime" ;;
esac
EOF
chmod +x "$TMP/bin/xdg-mime"
( export PATH=$TMP/bin:$PATH
  printf 'return {\n  fileManager = "archelon-files",\n}\n' > "$VARS"
  echo org.archelon.Files.desktop > "$TMP/mime"
  printf '{"dockPins": {"dock": [], "archelon": ["google-chrome", "org.archelon.Files", "foot"]}, "other": 1}\n' > "$SESSION"
  migrate
  expect "Super + E, folders and the Dock: COSMIC Files" \
    "$MIGRATION_STATUS $(grep -c '"cosmic-files",' "$VARS") $(cat "$TMP/mime") $(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(",".join(d["dockPins"]["archelon"]), d["other"])' "$SESSION")" \
    "0 1 com.system76.CosmicFiles.desktop google-chrome,com.system76.CosmicFiles,foot 1"
  printf '{"dockPins": {"archelon": ["com.system76.CosmicFiles", "org.archelon.Files"]}}\n' > "$SESSION"
  migrate
  expect "  COSMIC Files pinned already: Files just goes" \
    "$(python3 -c 'import json,sys; print(",".join(json.load(open(sys.argv[1]))["dockPins"]["archelon"]))' "$SESSION")" "com.system76.CosmicFiles"
  printf 'return {\n  fileManager = "nautilus",\n}\n' > "$VARS"
  echo org.gnome.Nautilus.desktop > "$TMP/mime"
  migrate
  expect "your own file manager and folder app: kept" "$MIGRATION_STATUS $(grep -c nautilus "$VARS") $(cat "$TMP/mime")" "0 1 org.gnome.Nautilus.desktop"
)
rm -f "$TMP/bin/xdg-mime" "$TMP/mime" "$VARS" "$SESSION"; export MIGRATIONS_DIR=$PREV_MIG

echo "== 1797081000-app-maximize-requests"
W=1797081000-app-maximize-requests
PREV_MIG=$MIGRATIONS_DIR; export MIGRATIONS_DIR=$ARCHELON_ROOT/migrations
CL=$XDG_CONFIG_HOME/hypr/user/classic.lua
mkdir -p "${CL%/*}"
# The classic.lua before: tiled windows' maximise requests ignored.
python3 - "$ARCHELON_ROOT/config/hypr/user/classic.lua" "$CL" <<'PY'
import sys
s = open(sys.argv[1]).read()
a = s.index("-- Apps' own maximise requests reach Hyprland"); b = s.index("M.suppress_maximize = ")
s = s[:a] + ("-- Apps' own maximise requests reach Hyprland only from floating windows: a tiled window's\n"
             "-- size is the layout's. (user/rules.lua's rule ignores them everywhere; this replaces it.)\n") + s[b:]
s = s.replace('''  -- What earlier versions added, still in a session that reloads into this one.
  pcall(hl.window_rule, { name = "classic-tiled-no-maximize", match = { float = false },
    suppress_event = "maximize", enabled = false })
''', '''  pcall(hl.window_rule, { name = "classic-tiled-no-maximize", match = { float = false }, suppress_event = "maximize" })
''')
open(sys.argv[2], "w").write(s)
PY
migrate
expect "maximise requests answered for tiled windows too: the repo's classic.lua" \
  "$MIGRATION_STATUS $(cmp -s "$CL" "$ARCHELON_ROOT/config/hypr/user/classic.lua" && echo same)" "0 same"
migrate
expect "second run: nothing changes" "$(cmp -s "$CL" "$ARCHELON_ROOT/config/hypr/user/classic.lua" && echo same)" "same"
printf -- '-- mine\nclassic-tiled-no-maximize\n' > "$CL"
migrate
expect "a classic.lua without that line: left alone" "$MIGRATION_STATUS $(head -1 "$CL")" "0 -- mine"
rm -f "$CL"; export MIGRATIONS_DIR=$PREV_MIG

echo "== 1797081100-no-tile-button"
W=1797081100-no-tile-button
PREV_MIG=$MIGRATIONS_DIR; export MIGRATIONS_DIR=$ARCHELON_ROOT/migrations
CL=$XDG_CONFIG_HOME/hypr/user/classic.lua
mkdir -p "${CL%/*}"
git -C "$ARCHELON_ROOT" show HEAD~1:config/hypr/user/classic.lua > "$CL" 2>/dev/null
if ! grep -q 'button(M.ICONS.tile,' "$CL"; then   # no history here: put the button back
  python3 - "$ARCHELON_ROOT/config/hypr/user/classic.lua" "$CL" <<'PY'
import sys
s = open(sys.argv[1]).read()
s = s.replace('''    button(M.ICONS.minimize,''', '''    button(M.ICONS.tile, [[hyprctl eval 'require("user.classic").tile_window()']])
    button(M.ICONS.minimize,''')
open(sys.argv[2], "w").write(s)
PY
fi
migrate
expect "the tile button is gone" "$MIGRATION_STATUS $(grep -c 'button(M.ICONS' "$CL") $(grep -c 'ICONS.tile,' "$CL")" "0 3 0"
cp "$CL" "$TMP/classic.once"
migrate
expect "second run: nothing changes" "$(cmp -s "$CL" "$TMP/classic.once" && echo same)" "same"
printf -- '-- mine\n' > "$CL"
migrate
expect "a classic.lua without the button: left alone" "$MIGRATION_STATUS $(head -1 "$CL")" "0 -- mine"
rm -f "$CL" "$TMP/classic.once"; export MIGRATIONS_DIR=$PREV_MIG

echo "== every repo migration is safe to run twice"
# Each on a home set up like the installer's (the repo's config/), with root steps only
# logged and the desktop's commands stubbed: the second run must succeed and change nothing.
STUBS=$TMP/stubs
mkdir -p "$STUBS"
for c in systemctl hyprctl Hyprland notify-send archelon-shell quickshell pkill killall gsettings dconf \
         xdg-mime xdg-settings xdg-desktop-menu update-desktop-database loginctl flatpak pacman yay paru \
         gtk-update-icon-cache archelon-plugin fc-cache plymouth-set-default-theme mkinitcpio ufw usermod \
         gpasswd chsh fprintd-list udevadm busctl gdbus dbus-send pgrep sudo nmcli pkexec; do
  printf '#!/bin/sh\nexit 0\n' > "$STUBS/$c"; chmod +x "$STUBS/$c"
done
printf '#!/bin/sh\necho "$*" >> "$TWICE_ROOT_LOG"\nexit 0\n' > "$STUBS/log-sudo"; chmod +x "$STUBS/log-sudo"
# Every call is a new second, so a migration that makes a dated backup on its second run
# always shows here, not only when the two runs happen to straddle a second.
cat > "$STUBS/date" <<EOF
#!/bin/sh
n=\$((\$(cat "\$TWICE_ROOT_LOG.tick" 2>/dev/null || echo 0) + 1)); echo "\$n" > "\$TWICE_ROOT_LOG.tick"
case "\$*" in *%S*) exec $(command -v date) -d "@\$((1800000000 + n))" "\$@" ;; esac
exec $(command -v date) "\$@"
EOF
chmod +x "$STUBS/date"
snapshot() { (cd "$1" && find . -path ./.cache -prune -o \( -type f -o -type l \) -print0 | LC_ALL=C sort -z \
  | xargs -0r sh -c 'for f; do if [ -L "$f" ]; then printf "%s -> %s\n" "$f" "$(readlink "$f")"; else printf "%s %s\n" "$f" "$(sha256sum < "$f")"; fi; done' sh); }
for f in "$ARCHELON_ROOT"/migrations/*.sh; do
  n=${f##*/}; n=${n%.sh}
  T2=$TMP/twice/$n
  mkdir -p "$T2/home/.config" "$T2/run"
  cp -R "$ARCHELON_ROOT"/config/. "$T2/home/.config/"
  (
    export HOME=$T2/home XDG_CONFIG_HOME=$T2/home/.config XDG_STATE_HOME=$T2/home/.local/state \
      XDG_DATA_HOME=$T2/home/.local/share XDG_CACHE_HOME=$T2/home/.cache XDG_RUNTIME_DIR=$T2/run \
      ARCHELON_SUDO=$STUBS/log-sudo TWICE_ROOT_LOG=$T2/root.log PATH=$STUBS:$PATH \
      MIGRATIONS_DIR=$ARCHELON_ROOT/migrations ARCHELON_LOG=$T2/log LOG=$T2/log
    run_migration "$n" >>"$T2/out" 2>&1; first=$MIGRATION_STATUS
    snapshot "$HOME" > "$T2/once"
    run_migration "$n" >>"$T2/out" 2>&1; second=$MIGRATION_STATUS
    snapshot "$HOME" > "$T2/twice"
    echo "$first $second $(cmp -s "$T2/once" "$T2/twice" && echo same || echo changed)" > "$T2/result"
  )
  expect "$n: twice in a row" "$(cat "$T2/result")" "0 0 same"
  [[ $(cat "$T2/result") = "0 0 same" ]] || { diff "$T2/once" "$T2/twice" | head -5; tail -5 "$T2/log" 2>/dev/null; } | sed 's/^/        /'
done

echo
if ((FAILS)); then echo "$FAILS of $COUNT failed"; exit 1; fi
echo "all $COUNT passed"
