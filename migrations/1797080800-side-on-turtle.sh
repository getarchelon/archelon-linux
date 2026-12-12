# shellcheck shell=bash
# scope: system
# The new logo: Archelon, the sea turtle, swimming side on (a solid shell with a red rim),
# the same as archelon.sh's. It goes everywhere the old top-down turtle was: the icon
# theme and /usr/share/archelon (About page, fastfetch), the boot splash (in the
# initramfs, so that is rebuilt), and the two signature wallpapers.

[[ -f $ARCHELON_ROOT/branding/logo/logo.svg ]] || exit 0

# Links (distro-dev) follow the repo already; only copies are replaced.
put() { [[ -L $2 ]] || install_root_file "$1" "$2"; }

put branding/logo/logo.ansi /usr/share/archelon/logo.ansi
put branding/logo/logo.svg /usr/share/archelon/logo.svg
put branding/logo/logo.svg /usr/share/icons/hicolor/scalable/apps/archelon.svg
for s in 64 256 512; do put "branding/logo/logo-$s.png" "/usr/share/archelon/logo-$s.png"; done
has_cmd gtk-update-icon-cache && as_root gtk-update-icon-cache -qtf /usr/share/icons/hicolor

wp=/usr/share/backgrounds/archelon
if [[ -d $wp ]]; then
  for f in archelon-signature.png archelon-mono-signature.png index.json; do
    put "branding/wallpapers/$f" "$wp/$f"
  done
fi

splash=/usr/share/plymouth/themes/archelon
if [[ -d $splash ]]; then
  changed=0
  if [[ ! -L $splash/logo.png ]] && ! cmp -s "$ARCHELON_ROOT/branding/plymouth/archelon/logo.png" "$splash/logo.png"; then
    install_root_file branding/plymouth/archelon/logo.png "$splash/logo.png"
    changed=1
  fi
  # The splash is read from the initramfs: rebuild it when the theme in use is Archelon's.
  if ((changed)) && grep -qs '^Theme=archelon' /etc/plymouth/plymouthd.conf && has_cmd mkinitcpio; then
    as_root mkinitcpio -P >/dev/null 2>&1 || warn "mkinitcpio -P failed; run it once by hand for the new boot splash"
  fi
fi
info "new logo: the turtle swims side on (icons, boot splash, signature wallpapers)"
