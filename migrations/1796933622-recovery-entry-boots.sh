# shellcheck shell=bash
# scope: system
# The "Archelon (recovery)" boot entry pointed at initramfs-linux-fallback.img, which
# Arch's linux preset no longer builds, so recovery couldn't start. It now uses the normal
# image; it still boots without quiet, so every message shows.

has_cmd bootctl || exit 0
esp=$(as_root bootctl --print-esp-path 2>/dev/null) || exit 0
[[ -n $esp ]] || exit 0
e=$esp/loader/entries/archelon-recovery.conf
as_root test -f "$e" || exit 0
as_root grep -q '^initrd[[:space:]]*/initramfs-linux-fallback\.img' "$e" || exit 0
as_root test -f "$esp/initramfs-linux-fallback.img" && exit 0   # still built here: leave it
as_root test -f "$esp/initramfs-linux.img" || exit 0
as_root sed -i 's|^\(initrd[[:space:]]*\)/initramfs-linux-fallback\.img|\1/initramfs-linux.img|' "$e"
info "boot menu: Archelon (recovery) starts again"
