# shellcheck shell=bash
# Your part of the move back to COSMIC Files (the system part: the migration before):
#   - Super + E opens it, where it opened Archelon Files (a file manager you chose
#     yourself in user/vars.lua is kept)
#   - folders open in it, where they opened in Archelon Files
#   - a Files pinned in the Dock becomes COSMIC Files

cfg=${XDG_CONFIG_HOME:-$HOME/.config}
state=${XDG_STATE_HOME:-$HOME/.local/state}

vars=$cfg/hypr/user/vars.lua
if [[ -f $vars && ! -L $vars ]] && grep -qE '^  fileManager += "archelon-files",$' "$vars"; then
  sed -i -E 's/^(  fileManager += )"archelon-files",$/\1"cosmic-files",/' "$vars"
  info "Super + E opens COSMIC Files"
fi

if has_cmd xdg-mime && [[ $(xdg-mime query default inode/directory 2>/dev/null) = org.archelon.Files.desktop ]]; then
  xdg-mime default com.system76.CosmicFiles.desktop inode/directory && info "folders open in COSMIC Files"
fi

# The Dock's pins (the shell's session.json): Files becomes COSMIC Files in its place, or
# just goes when COSMIC Files is pinned too.
session=$state/dms/session.json
if [[ -f $session && ! -L $session ]] && grep -q '"org\.archelon\.Files"' "$session"; then
  python3 - "$session" <<'PY' || warn "couldn't unpin Files from the Dock (unpin it yourself)"
import json, os, sys
path = sys.argv[1]
with open(path) as f:
    data = json.load(f)
pins = data.get("dockPins")
if isinstance(pins, dict):
    for name, ids in pins.items():
        if not isinstance(ids, list):
            continue
        out = []
        for i in ids:
            if i == "org.archelon.Files":
                i = "com.system76.CosmicFiles"
            if i not in out:
                out.append(i)
        pins[name] = out
tmp = path + ".archelon-new"
with open(tmp, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
os.replace(tmp, path)
PY
fi
exit 0
