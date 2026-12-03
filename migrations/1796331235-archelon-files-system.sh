# shellcheck shell=bash
# scope: system
# Archelon Files, the new file manager (the system part; yours: the next migration):
# archelon-files, the helper that copies, moves, trashes and searches for it, and its
# entry in the launcher. Plus what it uses for drives and thumbnails of PDFs and videos.
# COSMIC Files stays installed; remove it with: sudo pacman -Rns cosmic-files

# shellcheck source=lib/files.sh
declare -F install_files_app >/dev/null || source "$ARCHELON_ROOT/lib/files.sh"
if has_cmd pacman; then
  as_root pacman -S --needed --noconfirm udisks2 poppler ffmpegthumbnailer \
    || warn "Files: couldn't install udisks2, poppler and ffmpegthumbnailer (drives and some thumbnails won't show)"
fi
[[ -L /usr/local/bin/archelon-files ]] || install_files_app
info "Files: Archelon's own file manager (Super + E)"
