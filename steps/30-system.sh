# shellcheck shell=bash
# System-wide setup: session launcher, greeter, zram, GPU, services.

# Back up a root-owned file once before Archelon replaces it.
backup_root_file() {
  local f=$1
  [[ -f $f && ! -f $f.pre-archelon ]] || return 0
  as_root cp -a "$f" "$f.pre-archelon"
  [[ $DRY_RUN = 1 ]] || info "backed up $f -> $f.pre-archelon"
}

enable_units() {
  local u
  for u in "$@"; do
    if systemctl list-unit-files "$u" >/dev/null 2>&1; then
      as_root systemctl enable "$u" >/dev/null 2>&1 || warn "could not enable $u"
    else
      warn "no unit $u, skipped"
    fi
  done
}

# NetworkManager runs the network. A leftover systemd-networkd or iwd (archinstall can
# enable them) competes with it for the same interfaces, and wait-online then holds up
# every boot. The Wi-Fi region comes from the time zone's country, given to cfg80211 when
# it loads, so the channels allowed there are available; left alone if one is set.
setup_network() {
  local u conf=/etc/modprobe.d/archelon-wifi-region.conf tz cc zone _
  for u in systemd-networkd.service systemd-networkd.socket iwd.service; do
    systemctl is-enabled --quiet "$u" 2>/dev/null && as_root systemctl disable "$u" >/dev/null 2>&1
  done
  as_root systemctl mask systemd-networkd-wait-online.service >/dev/null 2>&1 || true

  [[ -f $conf ]] && return 0
  grep -qs '^WIRELESS_REGDOM=' /etc/conf.d/wireless-regdom && return 0
  grep -qs 'ieee80211_regdom=' /etc/modprobe.d/*.conf && return 0
  tz=$(readlink -f /etc/localtime 2>/dev/null) || return 0
  tz=${tz#*/zoneinfo/}
  while read -r cc _ zone _; do
    [[ $cc == \#* ]] && continue
    [[ $zone == "$tz" ]] && break
    cc=""
  done < /usr/share/zoneinfo/zone.tab
  [[ $cc =~ ^[A-Z]{2}$ ]] || return 0
  printf '# Wi-Fi region from the time zone (%s). Archelon.\noptions cfg80211 ieee80211_regdom=%s\n' \
    "$tz" "$cc" | write_root_file "$conf"
}

setup_display_manager() {
  local current
  current=$(readlink /etc/systemd/system/display-manager.service 2>/dev/null || true)
  current=${current##*/}
  if [[ -n $current && $current != greetd.service ]]; then
    warn "Another login manager is enabled: $current"
    if confirm "Switch to greetd (Archelon's login screen)?"; then
      as_root systemctl disable "$current"
    else
      info "Keeping $current. Pick the Hyprland session from it."
      return 0
    fi
  fi
  enable_units greetd.service
}

# The firewall: nothing comes in, everything goes out. A firewall someone already set up
# (ufw active) is left as it is. Docker publishes container ports around ufw; see README.
# Hardening that costs a desktop nothing: kernel settings (system/etc/sysctl.d), AppArmor
# with the profiles Arch ships (it takes effect once the boot step has added it to the
# kernel command line: lsm= in QUIET_PARAMS, steps/35-boot.sh, and after a restart),
# firmware metadata kept fresh for fwupd, and archelon-secureboot for Secure Boot.
setup_hardening() {
  install_root_file system/etc/sysctl.d/30-archelon-hardening.conf /etc/sysctl.d/30-archelon-hardening.conf
  [[ $DRY_RUN = 1 ]] || as_root sysctl -q -p /etc/sysctl.d/30-archelon-hardening.conf || true
  install_root_file system/etc/modprobe.d/30-archelon-hardening.conf /etc/modprobe.d/30-archelon-hardening.conf
  install_root_file system/etc/NetworkManager/conf.d/30-archelon-privacy.conf \
    /etc/NetworkManager/conf.d/30-archelon-privacy.conf
  install_root_file system/usr/local/bin/archelon-security /usr/local/bin/archelon-security 755
  install_root_file system/usr/local/bin/archelon-secureboot /usr/local/bin/archelon-secureboot 755
  install_root_file system/usr/local/bin/archelon-fingerprint /usr/local/bin/archelon-fingerprint 755
  install_root_file system/usr/local/lib/archelon/fingerprint-skip /usr/local/lib/archelon/fingerprint-skip 755
  install_root_file system/usr/share/archelon/fingerprint-unreliable /usr/share/archelon/fingerprint-unreliable
  enable_units apparmor.service fwupd-refresh.timer
  info "hardening: kernel settings, unused protocols blocked, Wi-Fi privacy, AppArmor, firmware updates checked"
}

setup_firewall() {
  if ! has_cmd ufw && [[ $DRY_RUN = 0 ]]; then
    warn "ufw isn't installed, so there's no firewall (pacman -S ufw, then run this again)"
    return 0
  fi
  local sudo=("${ARCHELON_SUDO:-sudo}")
  ((EUID == 0)) && sudo=()
  if [[ $DRY_RUN = 0 ]] && "${sudo[@]}" ufw status 2>/dev/null | grep -q '^Status: active'; then
    info "firewall: already on, your rules kept"
    return 0
  fi
  as_root ufw default deny incoming
  as_root ufw default allow outgoing
  as_root ufw --force enable
  enable_units ufw.service
  as_root systemctl start ufw.service
  info "firewall: on (incoming blocked, outgoing allowed)"
}

# The login screen: Archelon Shell's (shell/src/greeter.qml) in a bare Hyprland, started by
# archelon-greeter, with tuigreet as the fallback. The boot splash stays up until it draws.
install_greeter() {
  backup_root_file /etc/greetd/config.toml
  install_root_file system/etc/greetd/config.toml /etc/greetd/config.toml
  install_root_file system/usr/local/bin/archelon-greeter /usr/local/bin/archelon-greeter 755
  install_root_file system/usr/local/lib/archelon/greeter-folders /usr/local/lib/archelon/greeter-folders 755
  install_root_file system/etc/tmpfiles.d/archelon-greeter.conf /etc/tmpfiles.d/archelon-greeter.conf
  install_root_file system/etc/systemd/system/plymouth-quit.service.d/archelon-retain-splash.conf \
    /etc/systemd/system/plymouth-quit.service.d/archelon-retain-splash.conf
  [[ $DRY_RUN = 1 ]] && return 0
  as_root systemd-tmpfiles --create /etc/tmpfiles.d/archelon-greeter.conf || true
  as_root /usr/local/lib/archelon/greeter-folders || true
  as_root systemctl daemon-reload || true
}

install_system() {
  step "System"
  install_root_file system/usr/local/bin/hypr-session /usr/local/bin/hypr-session 755
  install_greeter
  # Unlock the gnome-keyring login keyring with the login password.
  backup_root_file /etc/pam.d/greetd
  install_root_file system/etc/pam.d/greetd /etc/pam.d/greetd
  install_root_file system/etc/systemd/zram-generator.conf /etc/systemd/zram-generator.conf

  # Desktop helpers and launcher entries.
  local f
  # Archelon Shell (shell/src, built by shell/build.sh; archelon-shell runs it with Quickshell).
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would build Archelon Shell into /usr/share/archelon/shell"
  else
    local shell_tmp
    shell_tmp=$(mktemp -d)
    # Built ahead of time on the Archelon USB image; used while the build inputs still match.
    local key
    # Same inputs, same order, as the USB image build (archelon-iso build.sh).
    key=$("$ARCHELON_ROOT/shell/key.sh")
    if [[ -f $ARCHELON_ROOT/prebuilt/shell/shell.qml && $(cat "$ARCHELON_ROOT/prebuilt/shell.key" 2>/dev/null) = "$key" ]]; then
      cp -R "$ARCHELON_ROOT/prebuilt/shell" "$shell_tmp/shell"
      as_root rm -rf /usr/share/archelon/shell
      as_root mkdir -p /usr/share/archelon
      as_root cp -r "$shell_tmp/shell" /usr/share/archelon/shell
      info "Archelon Shell (prebuilt)"
    elif run "$ARCHELON_ROOT/shell/build.sh" "$shell_tmp/shell"; then
      as_root rm -rf /usr/share/archelon/shell
      as_root mkdir -p /usr/share/archelon
      as_root cp -r "$shell_tmp/shell" /usr/share/archelon/shell
      info "Archelon Shell built"
    else
      warn "couldn't build Archelon Shell (see the log); run archelon-update once online to build it"
      key=""
    fi
    rm -rf "$shell_tmp"
    # archelon-update rebuilds the shell when this changes.
    if [[ -n $key ]]; then
      mkdir -p "${XDG_STATE_HOME:-$HOME/.local/state}/archelon"
      echo "$key" > "${XDG_STATE_HOME:-$HOME/.local/state}/archelon/shell.key"
    fi
  fi
  for f in archelon-screenshot archelon-record archelon-theme archelon-session archelon-shell archelon-style \
           archelon-agent-usage archelon-agent-statusline archelon-widgets archelon-update \
           archelon-rollback archelon-open-with archelon-titlebars archelon-commandslate archelon-dev; do
    install_root_file "system/usr/local/bin/$f" "/usr/local/bin/$f" 755
  done
  # The Developer menu's catalogue (archelon-dev reads the repo's first, kept current by updates).
  install_root_file packages/dev-menu.toml /usr/share/archelon/dev-menu.toml
  install_terminal_files
  install_plugin_system
  install_file_picker
  install_files_app
  for f in "$ARCHELON_ROOT"/system/usr/local/share/applications/*.desktop; do
    install_root_file "system/usr/local/share/applications/${f##*/}" "/usr/local/share/applications/${f##*/}"
  done
  for f in "$ARCHELON_ROOT"/branding/wallpapers/*.png; do
    install_root_file "branding/wallpapers/${f##*/}" "/usr/share/backgrounds/archelon/${f##*/}"
  done
  # Each wallpaper's accent colour, so archelon-theme can match wallpapers to themes.
  install_root_file branding/wallpapers/index.json /usr/share/backgrounds/archelon/index.json
  # Archelon's pixel-art app icons (branding/icons/make-icons.py), used by tidy-launcher.
  for f in "$ARCHELON_ROOT"/system/usr/share/icons/hicolor/scalable/apps/archelon-*.svg; do
    install_root_file "system/usr/share/icons/hicolor/scalable/apps/${f##*/}" \
      "/usr/share/icons/hicolor/scalable/apps/${f##*/}"
  done
  has_cmd gtk-update-icon-cache && as_root gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor
  install_root_file system/usr/share/archelon/AGENTS.md /usr/share/archelon/AGENTS.md
  install_root_file system/usr/local/lib/archelon/tidy-launcher /usr/local/lib/archelon/tidy-launcher 755
  install_root_file system/usr/local/lib/archelon/developer-folder /usr/local/lib/archelon/developer-folder 755
  install_root_file system/usr/local/lib/archelon/keyring-default /usr/local/lib/archelon/keyring-default 755
  install_root_file system/etc/pacman.d/hooks/archelon-launcher.hook /etc/pacman.d/hooks/archelon-launcher.hook
  as_root /usr/local/lib/archelon/tidy-launcher

  # GPU drivers run as Arch packages them (nvidia-utils sets the NVIDIA module options and
  # blacklists nouveau itself); Archelon adds no modprobe options or udev rules of its own.
  setup_network

  # Groups for brightness keys, input devices and audio.
  as_root usermod -aG video,input,audio "$USER"

  enable_units NetworkManager.service bluetooth.service power-profiles-daemon.service \
    fstrim.timer systemd-timesyncd.service
  [[ $BOOTLOADER = systemd-boot ]] && enable_units systemd-boot-update.service
  [[ $NVIDIA_DRIVER = open ]] && enable_units nvidia-suspend.service nvidia-hibernate.service \
    nvidia-resume.service nvidia-powerd.service
  if has_extra dev; then
    # Docker's daemon for the system, but you're not put in the docker group (it's
    # root without a password): docker asks for your password through sudo
    # (/usr/local/bin/docker); archelon-docker-sudoless on joins it, after a warning.
    enable_units docker.socket
    install_root_file system/usr/local/bin/docker /usr/local/bin/docker 755
    install_root_file system/usr/local/bin/archelon-docker-sudoless /usr/local/bin/archelon-docker-sudoless 755
  fi
  # Every user's session gets the Secret Service (org.freedesktop.secrets).
  as_root systemctl --global enable gnome-keyring-daemon.socket >/dev/null 2>&1 \
    || warn "could not enable gnome-keyring-daemon.socket"
  setup_display_manager
  setup_firewall
  setup_hardening
  ok "login screen, services, wallpapers, launcher, firewall, hardening"
}
