# shellcheck shell=bash
# scope: system
# Was: Archelon Files, Archelon's own file manager. It's gone again (COSMIC Files is the
# file manager: 1797180000-cosmic-files-system), so this keeps only what the file picker
# still uses: files-op, its helper, and what it needs for drives and thumbnails of PDFs
# and videos.

if has_cmd pacman; then
  as_root pacman -S --needed --noconfirm udisks2 poppler ffmpegthumbnailer \
    || warn "couldn't install udisks2, poppler and ffmpegthumbnailer (drives and some thumbnails won't show)"
fi
[[ -L /usr/local/lib/archelon/files-op ]] \
  || install_root_file system/usr/local/lib/archelon/files-op /usr/local/lib/archelon/files-op 755
exit 0
