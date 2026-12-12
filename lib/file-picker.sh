# shellcheck shell=bash
# Sourced by lib/common.sh, and by the migration that brings the picker to installs whose
# running updater loaded an older lib/common.sh (it has install_root_file, not this).

# Archelon's file picker as the only one: the command, the desktop portal's backend and
# the files that make the portal choose it; Qt apps are told to ask the portal too
# (qt5ct/qt6ct, in your home). GTK apps are told in hypr-session. files-op is the picker's
# helper: live folder updates, PDF and video thumbnails, search, Recent and the Trash.
install_file_picker() {
  install_root_file system/usr/local/bin/archelon-file-picker /usr/local/bin/archelon-file-picker 755
  install_root_file system/usr/local/lib/archelon/files-op /usr/local/lib/archelon/files-op 755
  install_root_file system/usr/local/lib/archelon/portal-filechooser /usr/local/lib/archelon/portal-filechooser 755
  install_root_file system/usr/share/xdg-desktop-portal/portals/archelon.portal /usr/share/xdg-desktop-portal/portals/archelon.portal
  install_root_file system/usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.archelon.service \
    /usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.archelon.service
  install_root_file system/etc/xdg/xdg-desktop-portal/hyprland-portals.conf /etc/xdg/xdg-desktop-portal/hyprland-portals.conf
  qt_dialogs_through_portal
}

qt_dialogs_through_portal() {
  local conf dir
  for dir in qt6ct qt5ct; do
    conf=${XDG_CONFIG_HOME:-$HOME/.config}/$dir/$dir.conf
    [[ $DRY_RUN == 1 ]] && continue
    mkdir -p "${conf%/*}"
    if [[ ! -f $conf ]]; then
      printf '[Appearance]\nstandard_dialogs=xdgdesktopportal\n' > "$conf"
    elif grep -q '^standard_dialogs=' "$conf"; then
      sed -i 's/^standard_dialogs=.*/standard_dialogs=xdgdesktopportal/' "$conf"
    elif grep -q '^\[Appearance\]' "$conf"; then
      sed -i '/^\[Appearance\]/a standard_dialogs=xdgdesktopportal' "$conf"
    else
      printf '\n[Appearance]\nstandard_dialogs=xdgdesktopportal\n' >> "$conf"
    fi
  done
}
