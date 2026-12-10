# Shared helpers for the Archelon installer. Sourced, not executed.
# shellcheck shell=bash
#
# Output: each stage is one line on screen (a spinner, then a check mark and a short
# summary). Everything the commands print goes to $LOG, which is shown only if
# something fails. --dry-run (or VERBOSE=1) prints every step instead.

ARCHELON_ROOT=${ARCHELON_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
DRY_RUN=${DRY_RUN:-0}
ARCHELON_URL=${ARCHELON_URL:-https://github.com/getarchelon/archelon-linux}
LOG_DIR=${XDG_CACHE_HOME:-$HOME/.cache}/archelon
LOG=${ARCHELON_LOG:-$LOG_DIR/install-$(date +%Y%m%d-%H%M%S).log}
mkdir -p "$LOG_DIR" 2>/dev/null || true

FANCY=0
[[ -t 1 && ${TERM:-dumb} != dumb ]] && FANCY=1
if ((FANCY)); then
  C_ACC=$'\e[38;2;14;165;233m' C_OK=$'\e[38;2;134;239;172m' C_WARN=$'\e[38;2;252;211;77m'
  C_ERR=$'\e[38;2;248;113;113m' C_DIM=$'\e[38;2;150;140;146m' C_B=$'\e[1m' C_OFF=$'\e[0m' CLR=$'\r\e[K'
else
  C_ACC='' C_OK='' C_WARN='' C_ERR='' C_DIM='' C_B='' C_OFF='' CLR=''
fi

# Symbols. The Linux console's fonts hold a few hundred characters: no ✓ ❯ ✗ ━, no
# braille spinner, no ▂▄▆ (the USB installer and the first-boot setup run there). On it,
# ones every console font has (checked against ter-v24b and the default font).
# shellcheck disable=SC2034  # used by lib/ui.sh and lib/wifi.sh
G_OK=✓ G_ERR=✗ G_SEL=❯ G_FILL=━ G_EMPTY=─ G_CURSOR=▏ G_ELL=… G_NEXT=› G_NONE=—
G_SPIN=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏) G_BARS=(▂ ▄ ▆ █)
# shellcheck disable=SC2034
if [[ ${TERM:-} == linux ]]; then
  G_OK=√ G_ERR=x G_SEL=► G_FILL=█ G_EMPTY=─ G_CURSOR=_ G_ELL=... G_NEXT='>' G_NONE=-
  G_SPIN=("|" / - "\\") G_BARS=(█ █ █ █)
fi

verbose() { [[ $DRY_RUN = 1 || ${VERBOSE:-0} = 1 ]] || ((!FANCY)); }
log() { printf '%s\n' "$*" >>"$LOG" 2>/dev/null || true; }

# ---- the live status line ----------------------------------------------------
STEP_TITLE="" STEP_OPEN=0 SPIN_PID="" SPIN_FILE=""

spin_start() {
  verbose && return 0
  [[ -n $SPIN_FILE ]] || SPIN_FILE=$(mktemp)
  printf '%s' "$1" >"$SPIN_FILE"
  [[ -n $SPIN_PID ]] && return 0
  (
    frames=("${G_SPIN[@]}") i=0
    trap 'exit 0' TERM
    while :; do
      printf '%s  %s%s%s  %s' "$CLR" "$C_ACC" "${frames[i++ % ${#frames[@]}]}" "$C_OFF" "$(<"$SPIN_FILE")"
      sleep 0.08
    done
  ) &
  SPIN_PID=$!
}
spin_text() { [[ -n $SPIN_FILE ]] && printf '%s' "$1" >"$SPIN_FILE"; return 0; }
spin_stop() {
  [[ -n $SPIN_PID ]] || return 0
  kill "$SPIN_PID" 2>/dev/null
  wait "$SPIN_PID" 2>/dev/null || true
  SPIN_PID=""
  printf '%s' "$CLR"
}
_cleanup() {
  spin_stop
  [[ -n $SPIN_FILE ]] && rm -f "$SPIN_FILE"
  ((FANCY)) && printf '\e[?25h'   # the cursor, if a question hid it (Ctrl+C)
  return 0
}
trap _cleanup EXIT
# Any command that fails (under set -e) ends with a clear message and the log,
# never silently. Set -E in the caller so functions inherit it.
_on_error() {
  local status=$? cmd=$BASH_COMMAND
  trap - ERR
  die "this step failed (exit $status): ${cmd:0:160}"
}
trap _on_error ERR

title_fmt() { printf '%s%-24s%s' "$C_B" "$1" "$C_OFF"; }

# A bar on the status line:  progress 54 73 "installing"
progress() {
  local n=$1 total=$2 label=${3:-} width=24 filled bar rest
  ((total > 0)) || return 0
  ((n > total)) && n=$total
  filled=$((n * width / total))
  printf -v bar '%*s' "$filled" ''; bar=${bar// /$G_FILL}
  printf -v rest '%*s' "$((width - filled))" ''; rest=${rest// /$G_EMPTY}
  spin_text "$(title_fmt "$STEP_TITLE")  $C_ACC$bar$C_DIM$rest  $n/$total $label$C_OFF"
}

# ---- what the steps call -------------------------------------------------------
step() {
  [[ $STEP_OPEN = 1 ]] && ok ""
  STEP_TITLE=$1 STEP_OPEN=1
  log "==> $1"
  if verbose; then printf '\n%s==>%s %s%s%s\n' "$C_ACC" "$C_OFF" "$C_B" "$1" "$C_OFF"; return 0; fi
  spin_start "$(title_fmt "$1")"
}
ok() {
  log "  ok $*"
  if verbose; then
    [[ -n $* ]] && printf '%s  %s%s %s\n' "$C_OK" "$G_OK" "$C_OFF" "$*"
    STEP_OPEN=0; return 0
  fi
  if [[ $STEP_OPEN = 1 ]]; then
    spin_stop
    printf '  %s%s%s  %s  %s%s%s\n' "$C_OK" "$G_OK" "$C_OFF" "$(title_fmt "$STEP_TITLE")" "$C_DIM" "$*" "$C_OFF"
    STEP_OPEN=0
  elif [[ -n $* ]]; then
    printf '  %s%s%s  %s  %s%s%s\n' "$C_OK" "$G_OK" "$C_OFF" "$(title_fmt "")" "$C_DIM" "$*" "$C_OFF"
  fi
}
info() {
  log "    $*"
  verbose && printf '    %s\n' "$*"
  return 0
}
warn() {
  log "WARN $*"
  local was=$SPIN_PID
  spin_stop
  printf '  %s!%s  %s\n' "$C_WARN" "$C_OFF" "$*" >&2
  [[ -n $was && $STEP_OPEN = 1 ]] && spin_start "$(title_fmt "$STEP_TITLE")"
  return 0
}
die() {
  log "ERROR $*"
  spin_stop
  printf '\n  %s%s%s  %s%s%s\n     %s\n' "$C_ERR" "$G_ERR" "$C_OFF" "$C_B" "${STEP_TITLE:-Archelon}" "$C_OFF" "$*" >&2
  if [[ -s $LOG ]] && ! verbose; then
    printf '\n%s' "$C_DIM" >&2
    tail -n 15 "$LOG" | sed 's/^/     /' >&2
    printf '%s\n     Full log: %s\n' "$C_OFF" "$LOG" >&2
  fi
  exit 1
}

# Ask on the terminal (the spinner pauses while waiting).  prompt VAR "Question"
prompt() {
  local __var=$1 __msg=$2 __ans=""
  spin_stop
  read -rp "$(printf '  %s?%s  %s ' "$C_ACC" "$C_OFF" "$__msg")" __ans </dev/tty || true
  printf -v "$__var" '%s' "$__ans"
  [[ $STEP_OPEN = 1 ]] && ! verbose && spin_start "$(title_fmt "$STEP_TITLE")"
  return 0
}

# Ask a yes/no question; default no. --yes answers yes to everything.
confirm() {
  [[ ${ASSUME_YES:-0} = 1 ]] && return 0
  local ans
  prompt ans "$1 [y/N]"
  [[ $ans =~ ^[Yy] ]]
}

# ---- running commands ------------------------------------------------------------
# Run a command with its output going to the log (or only print it in --dry-run).
run() {
  if [[ $DRY_RUN = 1 ]]; then
    printf '%s    [dry-run] %s%s\n' "$C_DIM" "$*" "$C_OFF"
    return 0
  fi
  log "\$ $*"
  if verbose; then
    "$@" 2>&1 | tee -a "$LOG"
    return "${PIPESTATUS[0]}"
  fi
  "$@" >>"$LOG" 2>&1
}

# Same, as root: sudo, or what ARCHELON_SUDO says (archelon-update uses pkexec without a terminal).
as_root() {
  if [[ $EUID -eq 0 ]]; then run "$@"; else run "${ARCHELON_SUDO:-sudo}" "$@"; fi
}

# Install one file from the repo to an absolute path, as root, with a mode.
#   install_root_file system/usr/local/bin/hypr-session /usr/local/bin/hypr-session 755
install_root_file() {
  local src=$ARCHELON_ROOT/$1 dest=$2 mode=${3:-644}
  [[ -f $src ]] || die "missing repo file: $1"
  install_root_atomic "$src" "$dest" "$mode"
}

# install -D, but written next to the target and renamed over it (one root call), so a
# kill or a power cut leaves the old file or the new one, never half of one: install
# alone removes the target first and then writes it. The log reads "install -Dm644 SRC DEST".
#   install_root_atomic SRC DEST [MODE]
install_root_atomic() {
  # shellcheck disable=SC2016  # expanded by the root shell
  as_root sh -c 'n="$3.archelon-new"; { install "$1" "$2" "$n" && { sync "$n" 2>/dev/null || :; } && mv -f "$n" "$3"; } || { rm -f "$n"; exit 1; }' \
    install -Dm"${3:-644}" "$1" "$2"
}

# shellcheck source=lib/file-picker.sh
source "$ARCHELON_ROOT/lib/file-picker.sh"
# shellcheck source=lib/terminal.sh
source "$ARCHELON_ROOT/lib/terminal.sh"
# shellcheck source=lib/browser.sh
source "$ARCHELON_ROOT/lib/browser.sh"
# shellcheck source=lib/files.sh
source "$ARCHELON_ROOT/lib/files.sh"
# shellcheck source=lib/neovim.sh
source "$ARCHELON_ROOT/lib/neovim.sh"

# The plugin system: archelon-plugin and its Lua sandbox, the agent's guide and editor
# types, the curated list, and the built-in plugins (plugins/ in the repo, replaced as a
# whole so a built-in that's gone is gone). Your own and installed plugins live in your
# home; archelon-plugin rebuild (at login, after updates) puts them in Beacon.
install_plugin_system() {
  local f d
  for f in archelon-plugin archelon-plugin-create; do
    install_root_file "system/usr/local/bin/$f" "/usr/local/bin/$f" 755
  done
  install_root_file system/usr/local/lib/archelon/plugin-runtime.lua /usr/local/lib/archelon/plugin-runtime.lua
  install_root_file system/usr/share/archelon/plugin-types/archelon.lua /usr/share/archelon/plugin-types/archelon.lua
  install_root_file system/usr/share/archelon/plugins-guide.md /usr/share/archelon/plugins-guide.md
  install_root_file plugins/catalog.toml /usr/share/archelon/plugin-catalog.toml
  as_root rm -rf /usr/share/archelon/plugins
  for d in "$ARCHELON_ROOT"/plugins/*/; do
    d=${d%/}
    for f in "$d"/*; do
      [[ -f $f ]] && install_root_file "plugins/${d##*/}/${f##*/}" "/usr/share/archelon/plugins/${d##*/}/${f##*/}"
    done
  done
  return 0
}

# Write stdin to a root-owned file.
write_root_file() {
  local dest=$1 mode=${2:-644} tmp
  tmp=$(mktemp)
  cat > "$tmp"
  if [[ $DRY_RUN = 1 ]]; then
    printf '%s    [dry-run] write %s:%s\n' "$C_DIM" "$dest" "$C_OFF"
    sed 's/^/        /' "$tmp"
  else
    install_root_atomic "$tmp" "$dest" "$mode"
  fi
  rm -f "$tmp"
}

# Print the package names in a list file (comments and blank lines dropped).
read_pkg_list() {
  local f=$ARCHELON_ROOT/packages/$1.txt
  [[ -f $f ]] || die "no package list: packages/$1.txt"
  sed -e 's/#.*//' -e 's/[[:space:]]\+$//' -e '/^$/d' "$f"
}

# pacman's keyring: without it no package signature can be checked and every install
# fails. The live USB sets it up at boot (pacman-init.service) and a fresh Arch normally
# has it, but neither is guaranteed (a slow or offline boot, a hand-made install), so
# check, and set it up when it isn't there. Ready means the Arch master keys are trusted,
# which --init (the local signing key) plus --populate (signing the master keys) gives.
# The keys are world-readable on a normal system; if they aren't, the check runs as root.
#   pacman_keyring_ready [gnupg dir]     ensure_pacman_keyring
pacman_keyring_ready() {
  local dir=${1:-/etc/pacman.d/gnupg} gpg=(gpg)
  if [[ $EUID -ne 0 && ( ! -r $dir/pubring.gpg || ! -r $dir/trustdb.gpg ) ]]; then
    [[ -e $dir/pubring.gpg ]] || return 1
    gpg=(sudo -n gpg)
  fi
  # The whole listing first: grep -q stopping early would fail gpg under pipefail.
  local keys
  keys=$("${gpg[@]}" --homedir "$dir" --batch --no-permission-warning --list-keys 2>/dev/null) || true
  if is_arm; then
    # Arch Linux ARM signs with its build keys, trusted once populated.
    grep -qE '^uid +\[ *(full|ultimate) *\].*@archlinuxarm\.org' <<<"$keys"
  else
    grep -qE '^uid +\[ *(full|ultimate) *\].*@master-key\.archlinux\.org' <<<"$keys"
  fi
}
ensure_pacman_keyring() {
  [[ $DRY_RUN = 1 ]] && return 0
  pacman_keyring_ready && return 0
  log "pacman keyring not set up: initialising it"
  spin_text "$(title_fmt "$STEP_TITLE")  ${C_DIM}setting up the package keys$C_OFF"
  # Bounded: a gpg-agent that hangs must not hang the install.
  as_root timeout 300 pacman-key --init || warn "pacman-key --init failed; see $LOG"
  as_root timeout 300 pacman-key --populate "$(keyring_name)" || warn "pacman-key --populate failed; see $LOG"
  if pacman_keyring_ready; then info "pacman keyring set up"
  else warn "couldn't confirm pacman's keyring; the install retries the keys if a package fails"; fi
  spin_text "$(title_fmt "$STEP_TITLE")"
  return 0
}

# A database lock left by a pacman that was cut off (power loss, a closed terminal) stops
# every later run with "unable to lock database". Only removed when nothing is using the
# package database: no pacman, no package tool that uses it directly (PackageKit, pamac),
# and nothing with the lock file open.
pacman_unlock_db() {
  local lock=${PACMAN_DB_LOCK:-/var/lib/pacman/db.lck}
  [[ -e $lock && $DRY_RUN != 1 ]] || return 0
  pgrep -x 'pacman|packagekitd|pamac-daemon|pamac|yay|paru|pacstrap' >/dev/null 2>&1 && return 0
  if has_cmd fuser && sudo -n fuser -s "$lock" 2>/dev/null; then return 0; fi
  log "removing a stale pacman lock ($lock)"
  as_root rm -f "$lock"
}

# Online? An https page first; with the clock far off its certificate looks invalid, so
# then NetworkManager's own check and plain http, which don't depend on the date.
net_online() {
  # No network at all (NetworkManager's last known state): answer at once.
  [[ $(nmcli networking connectivity 2>/dev/null) = none ]] && return 1
  curl -fsS --max-time 8 -o /dev/null https://archlinux.org 2>/dev/null && return 0
  [[ $(timeout 8 nmcli networking connectivity check 2>/dev/null) = full ]] && return 0
  curl -sS --max-time 6 -o /dev/null http://archlinux.org 2>/dev/null
}

# Package signatures carry dates: a clock that's far behind (a flat CMOS battery, a
# fresh board) makes them all look like they're from the future, and pacman refuses
# every package. Online, turn on network time and give it a moment to set the clock.
sync_clock() {
  [[ $DRY_RUN = 1 ]] && return 0
  has_cmd timedatectl || return 0
  [[ $(timedatectl show -p NTPSynchronized --value 2>/dev/null) = yes ]] && return 0
  as_root timedatectl set-ntp true >/dev/null 2>&1 || return 0
  local _
  for _ in $(seq 30); do
    [[ $(timedatectl show -p NTPSynchronized --value 2>/dev/null) = yes ]] && { log "clock synced: $(date -u)"; return 0; }
    sleep 1
  done
  log "clock not synced after 30s (now $(date -u)); carrying on"
  return 0
}

has_cmd() { command -v "$1" >/dev/null 2>&1; }

# The processor: x86_64 (Arch Linux), or aarch64 (Arch Linux ARM: an Apple-silicon Mac's
# virtual machine, tools/mac-vm.sh, or an ARM board). ARCHELON_ARCH overrides it (tests).
ARCH=${ARCHELON_ARCH:-$(uname -m)}
is_arm() { [[ $ARCH = aarch64 ]]; }
# pacman's keyring: the name pacman-key populates, and its package.
keyring_name() { if is_arm; then echo archlinuxarm; else echo archlinux; fi; }
keyring_pkg() { echo "$(keyring_name)-keyring"; }
has_pkg() { pacman -Qq "$1" >/dev/null 2>&1; }
dmi() { cat "${HW_ROOT:-}/sys/class/dmi/id/$1" 2>/dev/null || true; }

banner() {
  local version
  version=$(<"$ARCHELON_ROOT/VERSION")
  printf '\n'
  if ((FANCY)); then
    # The logo is drawn with half blocks (▀▄) the Linux console's fonts don't have.
    if [[ ${TERM:-} != linux && -f $ARCHELON_ROOT/branding/logo/logo.ansi ]]; then
      sed 's/^/     /' "$ARCHELON_ROOT/branding/logo/logo.ansi"
      printf '\n'
    fi
    printf '     %sARCHELON%s %sv%s%s\n' "$C_B" "$C_OFF" "$C_DIM" "$version" "$C_OFF"
    printf '     %sCustomisable and opinionated agentic Linux on Hyprland%s\n\n' "$C_DIM" "$C_OFF"
  else
    printf 'Archelon v%s: customisable and opinionated agentic Linux on Hyprland\n\n' "$version"
  fi
}
