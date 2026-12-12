# shellcheck shell=bash
# Copy Archelon's desktop config into ~/.config. Files it replaces are backed up;
# files Archelon doesn't ship (DMS's generated hypr/dms/*.lua, hypr/user/local.lua) are left alone.

install_user_config() {
  step "Desktop"
  local backup
  backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)"

  local opts=(-a --checksum --itemize-changes --backup "--backup-dir=$backup")
  [[ $DRY_RUN = 1 ]] && opts+=(--dry-run)
  local changes
  changes=$(rsync "${opts[@]}" "$ARCHELON_ROOT/config/" "$HOME/.config/" | grep -v '^\.' || true)  # '.' = attributes only, no content change
  local line n=0
  while IFS= read -r line; do [[ -n $line ]] && { info "$line"; n=$((n + 1)); }; done <<<"$changes"
  [[ -d $backup ]] && info "replaced files backed up to ${backup/#$HOME/\~}"

  init_theme
  # After the theme: Neovim's colours follow it (lib/neovim.sh). Only without a config of your own.
  install_nvim_config
  init_shell_style
  init_desktop_widgets
  link_agent_guides
  init_agent_statusline
  use_zsh
  # Folders open in the File Manager (COSMIC Files).
  [[ $DRY_RUN = 0 ]] && has_cmd xdg-mime \
    && run xdg-mime default com.system76.CosmicFiles.desktop inode/directory
  ok "$( ((n)) && echo "$n config files" || echo "config up to date" ) · theme: launcher > Theme"

  if [[ $DRY_RUN = 0 && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
    if "$HOME/.config/hypr/check.sh" --reload >/dev/null; then
      info "Hyprland config valid, reloaded"
    else
      warn "Hyprland reports config errors; run ~/.config/hypr/check.sh to see them"
    fi
  fi
}

# Desktop widgets. Coming from Predarch: its widgets get Archelon's names, so they keep
# showing. A fresh desktop gets Archelon's set (clock, weather, calendar, agent limits),
# written before the shell first starts, since it reads widget positions only then.
init_desktop_widgets() {
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would set up Archelon's desktop widgets"
    return 0
  fi
  local w=/usr/local/bin/archelon-widgets
  [[ -x $w ]] || return 0
  "$w" rename predarch archelon >/dev/null 2>&1 || true
  if ! /usr/local/bin/archelon-shell ipc call settings get fontFamily >/dev/null 2>&1; then
    "$w" defaults >/dev/null 2>&1 && info "desktop widgets: clock, weather, calendar, agent limits"
  fi
  return 0
}

# First install only: Ocean, dark, with GTK and Qt apps following the theme.
# Someone who already picked a theme keeps it.
init_theme() {
  local settings=$HOME/.config/dms/settings.json
  if [[ -f $settings ]] && grep -q '"matugenSeedColor"' "$settings"; then
    info "theme: keeping your current theme ($(archelon-theme list 2>/dev/null | grep -o '^ *[a-z#0-9]* .*<- current' | awk '{print $1}'))"
    return 0
  fi
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would set the theme to Ocean, dark mode"
    return 0
  fi
  python3 - "$settings" <<'PY'
import json, os, sys
p = sys.argv[1]
try:
    d = json.load(open(p))
except (OSError, ValueError):
    d = {}
# Let the shell colour every app it knows, not only itself.
for k in ("Gtk", "Hyprland", "Ghostty", "Firefox", "Kcolorscheme", "Vscode", "Zed", "Qt5ct", "Qt6ct"):
    d.setdefault("matugenTemplate" + k, True)
d.setdefault("runUserMatugenTemplates", True)
# The wallpaper picker and next/previous use Archelon's own set.
d.setdefault("wallpaperCyclingFolder", "/usr/share/backgrounds/archelon")
d.setdefault("wallpaperCyclingEnabled", False)
os.makedirs(os.path.dirname(p), exist_ok=True)
json.dump(d, open(p, "w"), indent=2)
PY
  /usr/local/bin/archelon-theme ocean >/dev/null 2>&1 || true
  /usr/local/bin/archelon-theme dark >/dev/null 2>&1 || true
  # Start on the ocean wallpaper, which goes with the Ocean accent.
  /usr/local/bin/archelon-shell ipc call wallpaper set /usr/share/backgrounds/archelon/archelon-ocean.png >/dev/null 2>&1 || true
  info "theme: Ocean, dark, ocean wallpaper"
}

# Archelon's look for the shell (archelon-style agent: black panels with a thin accent
# hairline, 2px corners, a flat bar on the top edge, the Agents panel), applied once per style version so later changes in Shell settings
# stick. The marker is a separate file because DMS drops unknown keys from settings.json.
# A first install has no bar yet; archelon-session applies the style at first login.
SHELL_STYLE=3   # 2: elegant replaced pixel; 3: agent, Archelon's own look, replaces elegant
init_shell_style() {
  local marker=$HOME/.config/archelon/shell-style
  [[ $(cat "$marker" 2>/dev/null) -ge $SHELL_STYLE ]] 2>/dev/null && return 0
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would apply the Archelon shell style (version $SHELL_STYLE)"
    return 0
  fi
  if [[ -f $HOME/.config/dms/settings.json ]]; then
    /usr/local/bin/archelon-style agent >/dev/null 2>&1 || warn "couldn't apply the shell style; run archelon-style agent"
  fi
  mkdir -p "${marker%/*}" && echo "$SHELL_STYLE" > "$marker"
  info "shell style: agent (black panels, accent hairline, 2px corners, Agents panel)"
}

# Claude Code reports its plan limits only to its status line; Archelon's status line
# saves them for the Agents panel. Set it only when the user has none of their own.
init_agent_statusline() {
  local settings=$HOME/.claude/settings.json
  has_cmd claude || [[ -d $HOME/.claude ]] || return 0
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would set Claude Code's status line to archelon-agent-statusline (if unset)"
    return 0
  fi
  python3 - "$settings" <<'PY'
import json, os, sys
p = sys.argv[1]
try:
    d = json.load(open(p))
except (OSError, ValueError):
    d = {}
if "statusLine" in d:
    sys.exit(0)
d["statusLine"] = {"type": "command", "command": "/usr/local/bin/archelon-agent-statusline"}
os.makedirs(os.path.dirname(p), exist_ok=True)
json.dump(d, open(p, "w"), indent=2)
PY
}

# Point the AI command-line tools at the Archelon guide, in a marked block so the
# user's own instructions in those files stay as they are.
link_agent_guides() {
  local guide=/usr/share/archelon/AGENTS.md
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would add the Archelon guide to ~/.claude/CLAUDE.md and ~/.codex/AGENTS.md"
    return 0
  fi
  python3 - "$guide" <<'PY'
import pathlib, re, sys
guide = pathlib.Path(sys.argv[1])
home = pathlib.Path.home()
begin, end = "<!-- archelon:begin -->", "<!-- archelon:end -->"
targets = {
    # Claude Code follows @imports in its user memory file.
    home / ".claude/CLAUDE.md": f"This machine runs Archelon. Follow its guide:\n@{guide}",
    # Codex reads ~/.codex/AGENTS.md as global instructions (no imports), so embed the text.
    home / ".codex/AGENTS.md": guide.read_text().strip() if guide.exists() else "",
}
for path, body in targets.items():
    if not body:
        continue
    block = f"{begin}\n{body}\n{end}"
    old = path.read_text() if path.exists() else ""
    if begin in old:
        new = re.sub(re.escape(begin) + r".*?" + re.escape(end), lambda _: block, old, flags=re.S)
    else:
        new = (old.rstrip() + "\n\n" if old.strip() else "") + block + "\n"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(new)
PY
  info "AI tools: Archelon guide linked for Claude Code and Codex"
}
