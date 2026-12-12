# shellcheck shell=bash
# scope: system
# Archelon Files is gone; COSMIC Files is the file manager again (the next migration moves
# Super + E, folders and the Dock back to it). This brings COSMIC Files back if it was
# removed, and takes out archelon-files and its launcher entry. files-op stays: the file
# picker uses it.

if has_cmd pacman && ! pacman -Q cosmic-files >/dev/null 2>&1; then
  as_root pacman -S --needed --noconfirm cosmic-files \
    || warn "couldn't install cosmic-files (Super + E needs a file manager: pacman -S cosmic-files)"
fi
bin=${ARCHELON_BIN:-/usr/local/bin}
apps=${ARCHELON_APPS:-/usr/local/share/applications}
gone=()
for f in "$bin/archelon-files" "$apps/org.archelon.Files.desktop"; do
  [[ -e $f || -L $f ]] && gone+=("$f")
done
if ((${#gone[@]})); then
  as_root rm -f "${gone[@]}"
  has_cmd update-desktop-database && { as_root update-desktop-database -q "$apps" || true; }
fi
info "Files: COSMIC Files is the file manager again (Archelon Files removed)"
exit 0
