#!/usr/bin/env bash
# Archelon installer.
#
# Turns an existing Arch Linux install into Archelon, customisable and opinionated
# agentic Linux on Hyprland (Lua config), with Archelon Shell and Arch's own drivers
# for the GPUs it finds.
#
# Run it as your normal user (it asks for sudo when it needs root):
#   ./install.sh                 interactive install
#   ./install.sh --dry-run       show everything it would do, change nothing
#
# Options:
#   --with=LIST      extras, comma-separated: dev, creative, office, social, gaming
#                    (asked at the start if not given)
#   --gaming         same as --with=gaming
#   --no-ai          skip Claude Code, Codex, Grok, Antigravity and CommandSlate
#   --yes            don't ask before each step
set -Eeuo pipefail

ARCHELON_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export ARCHELON_ROOT
# shellcheck source=lib/common.sh
source "$ARCHELON_ROOT/lib/common.sh"

EXTRAS="" EXTRAS_SET=0
WITH_AI=1

usage() { sed -n '2,/^set -Eeuo/{/^set/d;s/^# \{0,1\}//;p}' "$0"; }

while (($#)); do
  case $1 in
    --dry-run)       DRY_RUN=1 ;;
    --with=*)        EXTRAS+=",${1#*=}"; EXTRAS_SET=1 ;;
    --with)          EXTRAS+=",${2:?--with needs a list}"; EXTRAS_SET=1; shift ;;
    --gaming)        EXTRAS+=",gaming"; EXTRAS_SET=1 ;;
    --no-gaming)     EXTRAS_SET=1 ;;
    --no-ai)         WITH_AI=0 ;;
    --yes|-y)        ASSUME_YES=1 ;;
    -h|--help)       usage; exit 0 ;;
    *)               die "unknown option: $1 (see --help)" ;;
  esac
  shift
done
export DRY_RUN ASSUME_YES EXTRAS EXTRAS_SET WITH_AI

# shellcheck source=lib/hardware.sh
source "$ARCHELON_ROOT/lib/hardware.sh"
# shellcheck source=lib/wifi.sh
source "$ARCHELON_ROOT/lib/wifi.sh"

for s in "$ARCHELON_ROOT"/steps/[0-9]*.sh; do
  # shellcheck source=/dev/null
  source "$s"
done

banner
[[ $DRY_RUN = 1 ]] && printf '     %sDry run: shows every step, changes nothing.%s\n' "$C_DIM" "$C_OFF"

START_TIME=$SECONDS; export START_TIME
preflight
detect_hardware
ask_git_identity
choose_extras
[[ $WITH_AI = 1 ]] && start_user_apps     # downloads in the background while pacman runs
install_packages
install_browser
apply_git_identity
install_system
install_boot
install_user_config
install_branding
init_updates
[[ $WITH_AI = 1 ]] && wait_user_apps
finish
