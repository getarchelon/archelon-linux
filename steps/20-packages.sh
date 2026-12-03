# shellcheck shell=bash
# Install packages: base + desktop + Arch's GPU drivers and CPU microcode for what was detected.

enable_multilib() {
  if grep -q '^\[multilib\]' /etc/pacman.conf; then return 0; fi
  info "Enabling the [multilib] repo (32-bit libraries for Steam and GPU drivers)"
  as_root sed -i '/^#\[multilib\]/,/^#Include/ s/^#//' /etc/pacman.conf
  [[ $DRY_RUN = 1 ]] && return 0
  grep -q '^\[multilib\]' /etc/pacman.conf \
    || die "couldn't enable [multilib] in /etc/pacman.conf; uncomment it by hand and re-run"
  # Sync the new repo now (as a full upgrade, never -Sy alone) so its packages can be found.
  as_root pacman -Syu --noconfirm
}

collect_packages() {
  PKGS=()
  local list
  for list in base desktop; do mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list "$list"); done
  ((${#INTEL_GPUS[@]}))  && mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list gpu-intel)
  ((${#AMD_GPUS[@]}))    && mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list gpu-amd)
  case $NVIDIA_DRIVER in
    open)    mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list gpu-nvidia) ;;
    legacy|nouveau) mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list gpu-nouveau) ;;
  esac
  ((${#VIRTIO_GPUS[@]})) && mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list gpu-virtio)
  ((${#OTHER_GPUS[@]}))  && mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list gpu-generic)
  # A virtual machine: the guest agent, so the host can see its address and shut it down.
  if [[ $(systemd-detect-virt 2>/dev/null) =~ ^(qemu|kvm)$ ]]; then PKGS+=(qemu-guest-agent); fi
  [[ $WITH_AI = 1 ]] && mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list apps)
  [[ $WITH_AI = 0 ]] && mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list apps | grep -vx openai-codex)
  local x
  for x in $EXTRAS; do mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list "extras-$x"); done

  case $(cpu_vendor) in
    GenuineIntel) PKGS+=(intel-ucode) ;;
    AuthenticAMD) PKGS+=(amd-ucode) ;;
  esac

  # 32-bit graphics libraries are only for Steam and other 32-bit games (x86 only).
  if is_arm || ! has_extra gaming; then
    mapfile -t PKGS < <(printf '%s\n' "${PKGS[@]}" | grep -v '^lib32-')
  fi
  # Arch Linux ARM names its generic kernel linux-aarch64; Codex comes from its vendor
  # there (steps/25-user-apps.sh), as Arch Linux ARM doesn't package it.
  if is_arm; then
    mapfile -t PKGS < <(printf '%s\n' "${PKGS[@]}" \
      | sed -e 's/^linux$/linux-aarch64/' -e 's/^linux-headers$/linux-aarch64-headers/' | grep -vx openai-codex)
  fi
  mapfile -t PKGS < <(printf '%s\n' "${PKGS[@]}" | awk '!seen[$0]++')
}

# Download several packages at once (Arch's default is 5).
tune_pacman() {
  if grep -qE '^ParallelDownloads *= *([1-9][0-9]+)' /etc/pacman.conf; then return 0; fi
  if grep -qE '^#? *ParallelDownloads' /etc/pacman.conf; then
    as_root sed -i -E 's/^#? *ParallelDownloads.*/ParallelDownloads = 10/' /etc/pacman.conf
  else
    as_root sed -i 's/^\[options\]/[options]\nParallelDownloads = 10/' /etc/pacman.conf
  fi
  info "pacman: 10 parallel downloads"
}

install_packages() {
  step "Packages"
  tune_pacman
  collect_packages
  [[ " ${PKGS[*]} " == *" lib32-"* ]] && enable_multilib

  # Drop names the repos don't have, with a warning, rather than failing the whole install.
  # A system fresh from the USB image has no sync databases yet; then nothing can be
  # checked, so everything goes to pacman -Syu, which syncs first.
  local available missing=() keep=() p
  available=$( { pacman -Slq; pacman -Qq; } 2>/dev/null | sort -u)
  if [[ -z $(pacman -Slq core 2>/dev/null | head -1) && ${OFFLINE:-0} != 1 ]]; then
    keep=("${PKGS[@]}")
  else
    for p in "${PKGS[@]}"; do
      if grep -qxF "$p" <<<"$available"; then keep+=("$p"); else missing+=("$p"); fi
    done
  fi
  ((${#missing[@]})) && warn "not in your repos, skipped: ${missing[*]}"

  local new=()
  for p in "${keep[@]}"; do has_pkg "$p" || new+=("$p"); done
  info "${#keep[@]} packages, ${#new[@]} not installed yet"
  ((${#new[@]})) && info "new: ${new[*]}"

  if [[ ${OFFLINE:-0} = 1 ]]; then
    ((${#new[@]})) && warn "offline, not installed yet: ${new[*]}"
    ok "offline: $((${#keep[@]} - ${#new[@]})) of ${#keep[@]} already on the disk"
    return 0
  fi

  # The newest keys first: a keyring older than the packages (a USB stick from a few
  # months back) doesn't know packagers added since, and their packages would fail the
  # signature check. Only the keyring, and the full -Syu follows straight away.
  ensure_pacman_keyring
  as_root pacman -Sy --needed --noconfirm "$(keyring_pkg)" \
    || warn "couldn't update $(keyring_pkg) first; trying the install anyway"

  # -Syu, never -Sy alone: Arch doesn't support partial upgrades.
  pacman_install -Syu --needed --noconfirm "${keep[@]}"
  ok "${#new[@]} installed, ${#keep[@]} in total"
}

# pacman, with one automatic retry when it failed on package signatures (a keyring
# older than the packages, a download cut off half way): load the keys again, get the
# newest archlinux-keyring, and go again; pacman deletes the files that failed their
# check (--noconfirm answers its "delete it?" with yes). Anything else stops the install.
pacman_install() {
  local try st=0 from
  for try in 1 2; do
    st=0
    from=0
    [[ -f $LOG ]] && from=$(wc -l < "$LOG")
    if verbose; then as_root pacman "$@" || st=$?
    else pacman_with_progress "$@" || st=$?; fi
    ((st == 0)) && return 0
    if ((try == 2)) || ! signature_failure "$from"; then break; fi
    warn "some package signatures didn't check out; refreshing the keys and trying again"
    as_root pacman-key --populate "$(keyring_name)" || true
    as_root pacman -Sy --noconfirm "$(keyring_pkg)" || true
  done
  die "pacman failed (exit $st); see $LOG"
}
signature_failure() {   # signature_failure LINE: in the log after line LINE (this attempt)
  tail -n "+$((${1:-0} + 1))" "$LOG" 2>/dev/null | grep -qiE 'PGP signature|invalid or corrupted package|unknown trust|signature from .* is (invalid|marginal|unknown)|could not be looked up|keyring is not writable|failed to commit transaction \(invalid'
}

# pacman with its output in the log and a progress bar on the status line; returns
# pacman's exit status. Without a terminal pacman prints "Packages (N) ...", then one
# "<pkg> downloading..." and one "installing <pkg>..." line per package, so count those.
pacman_with_progress() {
  local line total=0 down=0 inst=0 status=1
  log "\$ sudo pacman $*"
  spin_text "$(title_fmt "$STEP_TITLE")  ${C_DIM}syncing package databases$C_OFF"
  while IFS= read -r line; do
    case $line in
      "pacman-exit "*) status=${line#pacman-exit }; continue ;;
      "") continue ;;   # (the exit status goes on its own line; pacman's last may lack one)
    esac
    printf '%s\n' "$line" >>"$LOG"
    case $line in
      Packages\ \(*\)*) total=${line#Packages (}; total=${total%%)*} ;;
      *" downloading..."*) down=$((down + 1)); ((total)) && progress "$down" "$total" "downloading" ;;
      installing\ *|upgrading\ *|reinstalling\ *)
        inst=$((inst + 1)); ((total)) && progress "$inst" "$total" "installing" ;;
      *"post-transaction hooks"*) spin_text "$(title_fmt "$STEP_TITLE")  ${C_DIM}finishing up$C_OFF" ;;
    esac
  # (No error trap in there: pacman failing is for the caller to handle.)
  done < <(trap - ERR; set +e; sudo pacman "$@" 2>&1; st=$?; printf '\npacman-exit %d\n' "$st")
  return "$status"
}
