# shellcheck shell=bash
# Your CommandSlate onto its current feed. CommandSlate's Linux builds moved to
# updates.commandslate.ai/app/stable and their versions started again at 0.1, so an
# AppImage from the old feed (command-slate/desktop/stable, now gone) never updates
# itself. One Archelon installed is replaced with the current build at your next login,
# in the background (archelon-session); your threads, data and settings stay.

cs=$ARCHELON_ROOT/system/usr/local/bin/archelon-commandslate
app=${XDG_DATA_HOME:-$HOME/.local/share}/archelon/apps/CommandSlate.AppImage
[[ -x $cs && -x $app ]] || exit 0
grep -q '^from an old feed' <<<"$("$cs" status 2>/dev/null)" || exit 0
pending=${XDG_STATE_HOME:-$HOME/.local/state}/archelon/commandslate-pending
mkdir -p "${pending%/*}" && : > "$pending"
info "CommandSlate: the current build replaces yours at your next login (archelon-commandslate install to do it now)"
exit 0
