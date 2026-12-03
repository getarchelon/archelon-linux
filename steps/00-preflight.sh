# shellcheck shell=bash
# Check this is a booted Arch system we can safely install onto.

preflight() {
  step "System check"
  [[ $EUID -ne 0 ]] || die "run as your normal user, not root (it uses sudo when needed)"
  [[ -f /etc/arch-release ]] || die "this isn't Arch Linux (no /etc/arch-release)"
  has_cmd pacman || die "pacman not found"
  [[ -d /run/systemd/system ]] || die "systemd isn't running (are you in a chroot?)"
  [[ $ARCH = x86_64 || $ARCH = aarch64 ]] || die "only x86_64 and aarch64 (Arch Linux ARM) are supported"

  if [[ $DRY_RUN = 0 ]]; then
    has_cmd sudo || die "sudo is missing: as root, run  pacman -S sudo  and add yourself to wheel"
    if ! sudo -n true 2>/dev/null; then
      spin_stop
      sudo -v -p "$(printf '  %s?%s  Your password, to install system packages: ' "$C_ACC" "$C_OFF")" || die "sudo failed"
      ! verbose && spin_start "$(title_fmt "$STEP_TITLE")"
    fi
    # Keep sudo alive for the rest of the run.
    while true; do sudo -n true; sleep 50; kill -0 "$$" 2>/dev/null || exit; done 2>/dev/null &
  fi
  # Before anything is installed: a lock left by an interrupted pacman, and a keyring that
  # was never set up, would each fail every package.
  pacman_unlock_db
  ensure_pacman_keyring

  # Right after boot Wi-Fi may still be connecting: give it up to a minute.
  local online=0 _
  for _ in 1 2 3 4 5 6; do
    if net_online; then online=1; break; fi
    [[ $DRY_RUN = 1 ]] && break
    sleep 5
  done
  # Still offline: pick a Wi-Fi network (lib/wifi.sh), then check again.
  if ((online == 0)) && [[ $DRY_RUN = 0 && -t 0 ]] && wifi_pick; then
    spin_start "$(title_fmt "$STEP_TITLE")  ${C_DIM}checking the connection$C_OFF"
    for _ in 1 2 3 4 5 6; do
      if net_online; then online=1; break; fi
      sleep 5
    done
    ! verbose && spin_start "$(title_fmt "$STEP_TITLE")"
  fi
  OFFLINE=0
  if ((online == 0)); then
    if [[ $DRY_RUN = 1 ]]; then
      warn "no internet (fine for a dry run)"
    elif [[ -f $ARCHELON_ROOT/prebuilt/from-usb ]]; then
      # Installed from the Archelon USB image: the system is already on the disk. Finish
      # what can be done offline; run the installer again once online for the rest.
      OFFLINE=1
      warn "no internet: finishing offline. Extras and AI tools need a connection;"
      warn "run ~/.local/share/archelon/install.sh again once you're online."
    else
      die "no internet connection"
    fi
  fi
  export OFFLINE
  # Signatures are checked against the clock: set it from the network before installing.
  ((online)) && sync_clock

  if [[ -d /sys/firmware/efi ]]; then BOOT_MODE=uefi; else BOOT_MODE=bios; fi
  # The loader that booted us reports itself in an EFI variable (readable without root).
  if grep -q 'Product: systemd-boot' <<<"$(bootctl status 2>/dev/null || true)"; then
    BOOTLOADER=systemd-boot
  elif [[ -f /etc/default/grub ]] && has_cmd grub-mkconfig; then
    BOOTLOADER=grub
  else
    BOOTLOADER=other
  fi
  ok "Arch Linux $(uname -r | cut -d- -f1), ${BOOT_MODE^^}, $BOOTLOADER"
}
