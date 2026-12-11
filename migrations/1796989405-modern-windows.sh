# shellcheck shell=bash
# Your part of the modern floating windows (the system part: 1796989404-modern-windows-system):
#   - user/classic.lua: titlebars in the window's own colour, thin icon buttons
#   - user/overrides.lua: a faint hairline round floating windows, an easy edge to grab
#   - user/look.lua: windows glide to a snap, a maximise or a new tile (no bounce); a
#     deeper shadow under the window in front
#   - Ghostty's settings (theme, font, padding), unless you have your own
#   - Super + Return opens archelon-terminal (Ghostty with a graphics card, foot
#     otherwise), where user/vars.lua still has Archelon's foot
# A file is replaced only while it is one Archelon shipped (0.11 to 0.14) and you haven't
# edited; one you changed is left alone, with a note. A copy goes to archelon-backup.

cfg=${XDG_CONFIG_HOME:-$HOME/.config}
declare -A shipped=(
  [classic]="0eda220fa32b76c91abb77d7500952a81b50a4ea58a7494961fdb9ae9bac5b9a 4be3bb139e234c8dec94aaaa6d4709840ff0e7824d8175e9425ed1eda29e378f 0f0b44b9c76121ab61da742df45d3f5d735499498af9d31388a33c277f7506fb"
  [look]="4e14cd48945b087dbe20d8f1c04a2453cf494798bb78a3f3070dcb70209aac43 443e0b29575cfee294925871ae14c52cd03d64c3cfe00ff9f1dde2f7bd78be5a"
  [overrides]="0b44fa4d3dfd82bfdd6b3caf705123e8a9b19d009c67592eebadde1cc6babba1 28b5d29f2d66be6055cb68bf96c38d656c6f66987ceaa2daa240d441147db9b6"
)
backup="$cfg/archelon-backup/$(date +%Y%m%d-%H%M%S)-modern-windows/hypr/user"
changed=0
for name in classic look overrides; do
  file=$cfg/hypr/user/$name.lua new=$ARCHELON_ROOT/config/hypr/user/$name.lua
  [[ -f $file && ! -L $file && -f $new ]] || continue
  cmp -s "$file" "$new" && continue
  sum=$(sha256sum "$file" | cut -d' ' -f1)
  if [[ " ${shipped[$name]} " != *" $sum "* ]]; then
    warn "user/$name.lua has your own changes, so it keeps them (the new one: $new)"
    continue
  fi
  mkdir -p "$backup" && cp -a "$file" "$backup/"
  install -m 644 "$new" "$file"
  changed=1
done
((changed)) && info "floating windows: new titlebars and edges (from your next login, or hyprctl reload)"

vars=$cfg/hypr/user/vars.lua
if [[ -f $vars && ! -L $vars ]] && grep -qE '^  terminal += "foot",$' "$vars"; then
  sed -i -E 's/^(  terminal += )"foot",$/\1"archelon-terminal",   -- Ghostty with a graphics card, foot otherwise (archelon-terminal)/' "$vars"
  info "Super + Return: $(archelon-terminal --which 2>/dev/null || echo foot)"
fi

if [[ ! -e $cfg/ghostty/config && ! -e $cfg/ghostty/config.ghostty ]]; then
  mkdir -p "$cfg/ghostty"
  cp "$ARCHELON_ROOT/config/ghostty/config" "$cfg/ghostty/config"
fi
exit 0
