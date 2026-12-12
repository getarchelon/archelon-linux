# shellcheck shell=bash
# scope: system
# More hardening, as new installs get it (steps/30-system.sh setup_hardening):
#   - kernel modules for network protocols and filesystems a desktop never uses can't be
#     loaded on demand any more (/etc/modprobe.d/30-archelon-hardening.conf)
#   - Wi-Fi privacy: each network sees its own made-up hardware address, scans use random
#     ones, and IPv6 goes out from temporary addresses (NetworkManager, from the next
#     time each network connects)
#   - tcp_rfc1337 in the kernel settings
#   - archelon-security, and Security Check in the launcher: one list of what protects
#     this computer and what to do about the rest

[[ -f $ARCHELON_ROOT/system/etc/modprobe.d/30-archelon-hardening.conf ]] || exit 0

install_root_file system/etc/sysctl.d/30-archelon-hardening.conf /etc/sysctl.d/30-archelon-hardening.conf
as_root sysctl -q -p /etc/sysctl.d/30-archelon-hardening.conf || true
install_root_file system/etc/modprobe.d/30-archelon-hardening.conf /etc/modprobe.d/30-archelon-hardening.conf
install_root_file system/etc/NetworkManager/conf.d/30-archelon-privacy.conf \
  /etc/NetworkManager/conf.d/30-archelon-privacy.conf
# Read again now; addresses change as each network next connects, not in the middle of one.
has_cmd nmcli && { nmcli general reload conf >/dev/null 2>&1 || true; }

bin=${ARCHELON_BIN:-/usr/local/bin}
[[ -L $bin/archelon-security ]] || install_root_file system/usr/local/bin/archelon-security "$bin/archelon-security" 755
install_root_file system/usr/local/share/applications/archelon-security.desktop \
  /usr/local/share/applications/archelon-security.desktop
[[ -L /usr/share/archelon/AGENTS.md ]] || install_root_file system/usr/share/archelon/AGENTS.md /usr/share/archelon/AGENTS.md
info "hardening: unused protocols blocked, Wi-Fi privacy; archelon-security checks it all"
