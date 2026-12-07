# shellcheck shell=bash
# scope: system
# A graphical login screen: Archelon Shell's (shell/src/greeter.qml) in a bare Hyprland,
# started by archelon-greeter, instead of the text one (tuigreet stays as its fallback).
# The boot splash now stays on screen until the login screen draws. Each person gets
# /var/lib/archelon/greeter/<user>/ for the wallpaper and colour their shell shares with it.
# Applies at the next restart.

etc=${ARCHELON_ETC:-/etc}
bin=${ARCHELON_BIN:-/usr/local/bin}
lib=${ARCHELON_LIB:-/usr/local/lib/archelon}

[[ -L $bin/archelon-greeter ]] || install_root_file system/usr/local/bin/archelon-greeter "$bin/archelon-greeter" 755
install_root_file system/usr/local/lib/archelon/greeter-folders "$lib/greeter-folders" 755
install_root_file system/etc/tmpfiles.d/archelon-greeter.conf "$etc/tmpfiles.d/archelon-greeter.conf"
install_root_file system/etc/systemd/system/plymouth-quit.service.d/archelon-retain-splash.conf \
  "$etc/systemd/system/plymouth-quit.service.d/archelon-retain-splash.conf"
# Only a greetd config Archelon wrote (it runs tuigreet with Archelon's greeting) is replaced.
if [[ ! -f $etc/greetd/config.toml ]] || grep -q "greeting 'Archelon'" "$etc/greetd/config.toml"; then
  install_root_file system/etc/greetd/config.toml "$etc/greetd/config.toml"
fi
if [[ -z ${ARCHELON_ETC:-} ]]; then
  if has_cmd systemd-tmpfiles; then as_root systemd-tmpfiles --create "$etc/tmpfiles.d/archelon-greeter.conf" || true; fi
  as_root "$lib/greeter-folders" || true
  if has_cmd systemctl; then as_root systemctl daemon-reload || true; fi
fi
