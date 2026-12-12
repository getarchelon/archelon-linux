# shellcheck shell=bash
# Your part of Ghostty being the only terminal (the system part: 1797200000-ghostty-only):
#   - Ghostty's settings get Ctrl + Shift + Z / X, up and down from one prompt to the next
#     (as foot had), when they are still the ones Archelon shipped and you haven't edited
#     them; settings you changed are left alone. A copy goes to archelon-backup.

cfg=${XDG_CONFIG_HOME:-$HOME/.config}
file=$cfg/ghostty/config new=$ARCHELON_ROOT/config/ghostty/config
shipped=" 92a0dcb0965b6f0afbfa5cbf3daef8f8ff557472650c8c7d2e9f49c9d2c65e97 769bbc771394cc1b1fda817e23318e6d21238cb65cf4211102fbbeaeabc59ee4 "
[[ -f $file && ! -L $file && -f $new ]] || exit 0
cmp -s "$file" "$new" && exit 0
if [[ $shipped != *" $(sha256sum "$file" | cut -d' ' -f1) "* ]]; then
  info "Ghostty's settings are your own, so they stay (prompt jumps: see $new)"
  exit 0
fi
backup="$cfg/archelon-backup/$(date +%Y%m%d-%H%M%S)-ghostty-only/ghostty"
mkdir -p "$backup" && cp -a "$file" "$backup/"
install -m 644 "$new" "$file"
info "Ghostty: Ctrl + Shift + Z / X jump between prompts (in new windows)"
exit 0
