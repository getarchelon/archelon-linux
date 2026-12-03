# shellcheck shell=bash
# The browser uses Archelon's titlebar ("Use system title bar and borders"). Drawing its
# own, it was told it was maximised when it wasn't, and a maximised window came out inset
# inside its own shadow on the Classic desktop. Now a double-click on the bar maximises
# and restores it to where it was, like every other window. Your profile only, and not
# if you set the option yourself. Chrome: Settings, Appearance, to change it back.

# shellcheck source=lib/browser.sh
declare -F browser_system_titlebar >/dev/null || source "$ARCHELON_ROOT/lib/browser.sh"

for b in google-chrome chromium; do
  has_cmd "$b" || continue
  if browser_system_titlebar "$b"; then
    info "$b: Archelon's titlebar"
  else
    info "$b is open: in it, Settings, Appearance, turn on \"Use system title bar and borders\""
  fi
done
exit 0
