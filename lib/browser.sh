# shellcheck shell=bash
# The browser's titlebar. Chrome and Chromium draw their own by default, with the tabs in
# it. Hyprland tells every window it is maximised (so apps leave their decorations off), and
# a browser drawing its own frame then gets it wrong on the Classic desktop: a restore button
# on a window that isn't maximised, and a maximised window drawn inset, inside its shadow.
# With "Use system title bar and borders" the browser leaves the frame to Archelon: the
# same titlebar as every other window, where a double-click maximises and restores.
# Tiled, there is no bar at all, and the tabs keep the top of the window.

# browser_system_titlebar google-chrome|chromium: for your profile, unless you chose
# otherwise in the browser's settings (Appearance) or it's open now (it would write its
# own settings back on closing). Returns 1 when the browser was open.
browser_system_titlebar() {
  local dir=${XDG_CONFIG_HOME:-$HOME/.config}/$1 proc=chrome
  [[ $1 = chromium ]] && proc=chromium
  if pgrep -u "$(id -u)" -x "$proc" >/dev/null 2>&1; then
    return 1
  fi
  [[ $DRY_RUN = 1 ]] && return 0
  mkdir -p "$dir/Default"
  python3 - "$dir/Default/Preferences" <<'PY'
import json, os, sys
path = sys.argv[1]
try:
    with open(path) as f:
        prefs = json.load(f)
except FileNotFoundError:
    prefs = {}
browser = prefs.setdefault("browser", {})
if "custom_chrome_frame" not in browser:
    browser["custom_chrome_frame"] = False
    tmp = path + ".archelon"
    with open(tmp, "w") as f:
        json.dump(prefs, f, separators=(",", ":"))
    os.replace(tmp, path)
PY
}
