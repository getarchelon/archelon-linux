#!/bin/bash
# Archelon in a virtual machine on an Apple-silicon Mac, as fast as a VM gets there:
# native ARM (Arch Linux ARM, no x86 emulation), Apple's hypervisor through UTM's QEMU,
# and a virtio GPU with host-accelerated OpenGL (VirGL on Metal) for Hyprland.
#
#   tools/mac-vm.sh create    build the VM in UTM, set up Arch Linux ARM, install Archelon
#                             from this checkout, and start it at the login screen
#   tools/mac-vm.sh install   finish a create that stopped after its first boot
#   tools/mac-vm.sh sync      copy this checkout in again and re-run the installer
#   tools/mac-vm.sh ssh [CMD] a shell in the VM (as you)
#   tools/mac-vm.sh console   its serial console (boot messages, a login prompt)
#   tools/mac-vm.sh ip        the VM's address
#   tools/mac-vm.sh start | stop
#   tools/mac-vm.sh delete    remove the VM from UTM (asks first; the download is kept)
#
# Settings (environment): VM_NAME (Archelon), VM_CPUS (all cores but 2, at most 12),
# VM_RAM_GB (half the Mac's memory, at most 16), VM_DISK_GB (96), VM_USER (your Mac
# user name), VM_PASSWORD (asked), VM_RETINA (1: full Retina resolution, sharp text;
# 0: half, lighter on the GPU), ARCHELON_INSTALL_ARGS (passed to install.sh).
#
# Needs: macOS on Apple silicon, UTM 5 or newer (https://mac.getutm.app), and
#   brew install gnupg mtools gptfdisk
# The first run downloads Arch Linux ARM (about 830 MB, signature checked) to
# ~/Library/Caches/archelon-vm. The first time, macOS asks whether this terminal may
# control UTM: allow it.
#
# How the disk is made without Linux on the Mac: the Arch Linux ARM root file system
# becomes a boot image (an initramfs) on a small EFI partition. Its first boot partitions
# nothing and needs no network: it formats the root partition, copies itself there, sets
# up your user and the boot loader, and powers off. From then on it is a normal Arch
# Linux ARM install, and the installer runs in it over SSH.
set -Eeuo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
VM_NAME=${VM_NAME:-Archelon}
CACHE=${ARCHELON_VM_CACHE:-$HOME/Library/Caches/archelon-vm}
WORK=$CACHE/$VM_NAME
KEY=$WORK/id_ed25519
ALARM_URL=http://os.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz
# Arch Linux ARM Build System, the key its root file systems are signed with
# (https://archlinuxarm.org/about/package-signing).
ALARM_KEY=68B3537F39A313B3E574D06777193F152BDBE6A6
UTM_APP=/Applications/UTM.app

if [[ -t 1 ]]; then B=$'\e[1m' A=$'\e[38;2;14;165;233m' G=$'\e[32m' Y=$'\e[33m' R=$'\e[31m' D=$'\e[2m' O=$'\e[0m'
else B='' A='' G='' Y='' R='' D='' O=''; fi
step() { printf '\n%s==>%s %s%s%s\n' "$A" "$O" "$B" "$*" "$O"; }
info() { printf '    %s\n' "$*"; }
ok()   { printf '    %s✓%s %s\n' "$G" "$O" "$*"; }
warn() { printf '    %s!%s %s\n' "$Y" "$O" "$*" >&2; }
die()  { printf '%s✗ %s%s\n' "$R" "$*" "$O" >&2; exit 1; }

# ---- the Mac -----------------------------------------------------------------

defaults_for_mac() {
  local cores mem
  cores=$(sysctl -n hw.ncpu)
  mem=$(( $(sysctl -n hw.memsize) / 1073741824 ))
  VM_CPUS=${VM_CPUS:-$(( cores > 6 ? (cores - 2 > 12 ? 12 : cores - 2) : 4 ))}
  VM_RAM_GB=${VM_RAM_GB:-$(( mem / 2 > 16 ? 16 : (mem / 2 < 6 ? 6 : mem / 2) ))}
  VM_DISK_GB=${VM_DISK_GB:-96}
  VM_RETINA=${VM_RETINA:-1}
  VM_USER=${VM_USER:-$(id -un | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9_-')}
  [[ $VM_USER =~ ^[a-z_][a-z0-9_-]*$ ]] || die "VM_USER '$VM_USER' isn't a valid Linux user name"
}

need_mac() {
  [[ $(uname -s) = Darwin && $(uname -m) = arm64 ]] || die "this is for Macs with Apple silicon"
  [[ -d $UTM_APP ]] || die "UTM isn't installed: https://mac.getutm.app (or brew install --cask utm)"
  local v
  v=$(defaults read "$UTM_APP/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null || echo 0)
  [[ ${v%%.*} -ge 5 ]] || die "UTM $v is too old for GPU acceleration in Linux: update to UTM 5 or newer"
  local missing=() t
  for t in gpg sgdisk mformat mcopy bsdtar ssh curl; do command -v "$t" >/dev/null || missing+=("$t"); done
  ((${#missing[@]} == 0)) || die "missing: ${missing[*]}  (brew install gnupg mtools gptfdisk)"
  mkdir -p "$WORK"
}

osa() { osascript -e "$1" 2>&1; }
vm_id() { cat "$WORK/utm-id" 2>/dev/null || true; }
vm_status() {
  local id; id=$(vm_id); [[ -n $id ]] || { echo none; return; }
  osa "tell application \"UTM\" to get status of virtual machine id \"$id\"" | tr -d '\r' || echo none
}
vm_start() { osa "tell application \"UTM\" to start virtual machine id \"$(vm_id)\"" >/dev/null; }
vm_stop()  { osa "tell application \"UTM\" to stop virtual machine id \"$(vm_id)\" by request" >/dev/null || true; }
wait_status() {   # wait_status STATUS SECONDS
  local i
  for ((i = 0; i < $2; i += 2)); do [[ $(vm_status) = "$1" ]] && return 0; sleep 2; done
  return 1
}

vm_hostname() { echo "$VM_NAME" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9-\n' '-'; }

# The address the Mac's DHCP server (vmnet, UTM's shared network) gave the VM. systemd-networkd
# identifies itself by a DUID rather than its MAC, so the lease is found by host name (the
# file lists the newest first), or by MAC in the Mac's ARP table.
vm_ip() {
  local mac want ip
  mac=$(cat "$WORK/mac" 2>/dev/null) || return 1
  ip=$(awk -v name="$(vm_hostname)" '
    /^\{/ { ip = ""; n = "" }
    /ip_address=/ { sub(/.*ip_address=/, ""); ip = $0 }
    /^[ \t]*name=/ { sub(/.*name=/, ""); n = $0 }
    /^\}/ { if (n == name) { print ip; exit } }' /var/db/dhcpd_leases 2>/dev/null)
  if [[ -z $ip ]]; then
    # ARP writes each byte without its leading zero (52:54:0:a:...).
    want=$(echo "$mac" | tr '[:upper:]' '[:lower:]' | sed -E 's/(^|:)0([0-9a-f])/\1\2/g')
    ip=$(arp -an 2>/dev/null | awk -v m="$want" '$4 == m { gsub(/[()]/, "", $2); print $2; exit }')
  fi
  [[ -n $ip ]] && echo "$ip"
}

# The serial console's output, until the VM stops (connecting as soon as QEMU listens).
follow_console() {
  local port i
  port=$(cat "$WORK/serial-port" 2>/dev/null) || return 1
  for ((i = 0; i < 30; i++)); do nc -z 127.0.0.1 "$port" 2>/dev/null && break; sleep 0.5; done
  nc -d 127.0.0.1 "$port" </dev/null | tr -d '\r'
}

ssh_vm() {   # ssh_vm USER [ssh args...]
  local user=$1 ip; shift
  ip=$(vm_ip) || die "the VM has no address yet (is it running? tools/mac-vm.sh start)"
  ssh -q -i "$KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
    -o ConnectTimeout=5 -o ServerAliveInterval=15 "$user@$ip" "$@"
}
wait_ssh() {   # wait_ssh USER SECONDS
  local i
  for ((i = 0; i < $2; i += 3)); do
    vm_ip >/dev/null 2>&1 && ssh_vm "$1" true 2>/dev/null && return 0
    sleep 3
  done
  return 1
}

# ---- Arch Linux ARM ----------------------------------------------------------

fetch_alarm() {
  local tar=$CACHE/ArchLinuxARM-aarch64-latest.tar.gz gnupg
  if [[ ! -f $tar ]]; then
    step "Downloading Arch Linux ARM (about 830 MB)"
    curl -fL --progress-bar -o "$tar.part" "$ALARM_URL"
    curl -fsSL -o "$tar.part.sig" "$ALARM_URL.sig"
    mv "$tar.part.sig" "$tar.sig"; mv "$tar.part" "$tar"
  fi
  # The mirror has no HTTPS: the signature is what makes the download trustworthy.
  gnupg=$(mktemp -d "$CACHE/gnupg.XXXXXX"); chmod 700 "$gnupg"
  curl -fsSL "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x$ALARM_KEY" \
    | gpg --homedir "$gnupg" --batch --quiet --import 2>/dev/null || true
  if ! grep -q "^\[GNUPG:\] VALIDSIG .* $ALARM_KEY\$" \
       <<<"$(gpg --homedir "$gnupg" --batch --status-fd 1 --verify "$tar.sig" "$tar" 2>/dev/null)"; then
    rm -rf "$gnupg"; rm -f "$tar" "$tar.sig"
    die "Arch Linux ARM's signature didn't check out; the download was removed (run again)"
  fi
  rm -rf "$gnupg"
  ok "Arch Linux ARM ($(date -r "$tar" '+%d %b %Y'), signed by its build system)"
  ALARM_TAR=$tar
}

# ---- the setup image -----------------------------------------------------------

# Runs as the first process of the setup boot, from the Arch Linux ARM root file system
# in memory. Kept in this file so the tool is one script.
setup_script() {
  cat <<'SETUP'
#!/bin/bash
# Archelon VM setup: copy this system (in memory) onto the disk, set it up, power off.
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/bin
mount -t proc proc /proc; mount -t sysfs sysfs /sys; mount -t devtmpfs devtmpfs /dev
mkdir -p /dev/pts /run /tmp; mount -t tmpfs tmpfs /run; mount -t tmpfs tmpfs /tmp
ln -sf /proc/self/fd /dev/fd
# The serial console (the Mac's terminal follows it) and the VM's screen.
exec </dev/console >/dev/console 2>&1
exec > >(tee /dev/tty1) 2>&1
say()  { printf '\n\e[1;36m==>\e[0m \e[1m%s\e[0m\n' "$*"; }
# As the first process, this script must never exit (the kernel panics): power off and wait.
off()  { sync; echo o > /proc/sysrq-trigger; while :; do sleep 60; done; }
fail() { printf '\n\e[1;31mArchelon VM setup failed: %s\e[0m\nPowering off in 10 minutes.\n' "$*"; sleep 600; off; }
. /archelon/setup.conf
cp /archelon/run/* /run/   # the password and SSH key, for the chroot below (bound to /run)

say "Archelon VM setup"
# Arch Linux ARM's kernel has the virtio and file-system drivers as modules.
modprobe -a virtio_pci virtio_blk virtio_net virtio_gpu ext4 vfat nls_cp437 nls_iso8859_1 2>/dev/null
disk=/dev/vda
for _ in $(seq 100); do [ -b ${disk}2 ] && break; sleep 0.1; done
[ -b ${disk}2 ] || fail "no disk at $disk"

say "Formatting the root partition"
# (mke2fs: this in-memory toolbox lost its hard links, mkfs.ext4 among them.)
mke2fs -t ext4 -F -q -E nodiscard -L archelon ${disk}2 || fail "mke2fs"
mount ${disk}2 /mnt || fail "mount root"
mkdir -p /mnt/boot && mount -t vfat ${disk}1 /mnt/boot || fail "mount the EFI partition"
tarball=/mnt/boot/archelon-alarm.tar.gz

say "Unpacking Arch Linux ARM onto the disk"
# From the signed download itself, so hard links, capabilities and ACLs come out as shipped.
bsdtar --numeric-owner --xattrs --acls -xpf "$tarball" -C /mnt --exclude ./boot || fail "unpacking the system"
# /boot is the EFI partition (FAT): no owners or permissions to keep.
mkdir -p /tmp/boot && bsdtar -xf "$tarball" -C /tmp ./boot && cp -r /tmp/boot/. /mnt/boot/ || fail "copying the kernel"
mkdir -p /mnt/proc /mnt/sys /mnt/dev /mnt/run /mnt/tmp /mnt/mnt

say "Setting it up"
root_uuid=$(blkid -s UUID -o value ${disk}2); boot_uuid=$(blkid -s UUID -o value ${disk}1)
cat > /mnt/etc/fstab <<EOF
# <file system> <dir> <type> <options> <dump> <pass>
UUID=$root_uuid  /      ext4  rw,noatime  0 1
UUID=$boot_uuid  /boot  vfat  rw,noatime,fmask=0077,dmask=0077  0 2
EOF
echo "$VM_HOSTNAME" > /mnt/etc/hostname
[ -n "$VM_TZ" ] && [ -e "/mnt/usr/share/zoneinfo/$VM_TZ" ] && ln -sf "/usr/share/zoneinfo/$VM_TZ" /mnt/etc/localtime
for l in en_US.UTF-8 $VM_LOCALE; do sed -i "s/^#\($l UTF-8\)/\1/" /mnt/etc/locale.gen; done
echo "LANG=$VM_LOCALE" > /mnt/etc/locale.conf
for d in proc sys dev run; do mount --bind /$d /mnt/$d; done
chroot /mnt /bin/bash -s <<EOF || fail "configuring users and boot"
set -e
locale-gen >/dev/null
userdel -r alarm 2>/dev/null || true
useradd -m -G wheel -s /bin/bash "$VM_USER"
printf '%s:%s\n' "$VM_USER" "\$(cat /run/archelon-password)" | chpasswd
passwd -l root >/dev/null
install -d -m700 -o "$VM_USER" -g "$VM_USER" /home/$VM_USER/.ssh
install -m600 -o "$VM_USER" -g "$VM_USER" /run/archelon-key.pub /home/$VM_USER/.ssh/authorized_keys
# Root by key only until the Mac has installed sudo; it removes this itself.
install -d -m700 /root/.ssh && install -m600 /run/archelon-key.pub /root/.ssh/authorized_keys
mkinitcpio -P >/dev/null 2>&1 || true
EOF
cat > /mnt/boot/loader/loader.conf <<EOF
default archelon.conf
timeout 0
console-mode keep
EOF
cat > /mnt/boot/loader/entries/archelon.conf <<EOF
title   Arch Linux ARM (Archelon)
linux   /Image
initrd  /initramfs-linux.img
options root=UUID=$root_uuid rw console=ttyAMA0 console=tty0
EOF
if [ -f /mnt/boot/initramfs-linux-fallback.img ]; then
  sed -e 's/^title .*/title   Arch Linux ARM (Archelon, fallback)/' -e 's|initramfs-linux.img|initramfs-linux-fallback.img|' \
    /mnt/boot/loader/entries/archelon.conf > /mnt/boot/loader/entries/archelon-fallback.conf
fi
for d in run dev sys proc; do umount /mnt/$d; done
# Setup is done: its files go, and the disk boots Arch Linux ARM from now on.
rm -f "$tarball" /mnt/boot/archelon-rootfs.cpio.gz /mnt/boot/archelon-setup.cpio.gz /mnt/boot/loader/entries/setup.conf
sync; umount /mnt/boot /mnt; sync
say "Done. Powering off."
sleep 1
off
SETUP
}

# The disk: GPT with a 2 GiB EFI partition (systemd-boot, the kernel, and for the first
# boot the setup image) and the root partition, empty until the setup boot formats it.
build_disk() {
  local img=$WORK/disk.img esp tmp tz locale
  step "Making the disk"
  rm -f "$img"
  mkfile -n "${VM_DISK_GB}g" "$img"
  # (No -q: sgdisk 1.0.10 then quietly writes nothing.)
  sgdisk -o -n 1:1M:+2G -t 1:EF00 -c 1:boot -n 2:0:0 -t 2:8305 -c 2:archelon "$img" >/dev/null
  grep -q ' EF00 ' <<<"$(sgdisk -p "$img")" || die "couldn't partition the disk"
  esp="$img@@1M"
  mformat -i "$esp" -F -v BOOT -T $((2 * 1024 * 1024 * 2)) -h 64 -s 32 :: \
    || die "couldn't format the EFI partition"
  tmp=$(mktemp -d "$WORK/build.XXXXXX")

  info "boot loader and kernel"
  ( cd "$tmp" && bsdtar -xf "$ALARM_TAR" ./boot/Image ./usr/lib/systemd/boot/efi/systemd-bootaa64.efi )
  mmd -i "$esp" ::/EFI ::/EFI/BOOT ::/loader ::/loader/entries
  mcopy -i "$esp" "$tmp/usr/lib/systemd/boot/efi/systemd-bootaa64.efi" ::/EFI/BOOT/BOOTAA64.EFI
  mcopy -i "$esp" "$tmp/boot/Image" ::/Image

  info "the setup image (Arch Linux ARM's tools, in memory on its first boot)"
  # Only a toolbox: converting to cpio loses hard links and capabilities, so the system
  # on the disk is unpacked from the signed tarball itself (copied in below).
  bsdtar -cf - --format newc --exclude ./usr/lib/firmware --exclude ./usr/share/man \
    --exclude ./usr/share/doc --exclude ./usr/share/locale --exclude ./usr/share/info \
    --exclude ./usr/include --exclude ./usr/share/i18n "@$ALARM_TAR" | gzip -1 > "$tmp/rootfs.cpio.gz"
  mcopy -i "$esp" "$ALARM_TAR" ::/archelon-alarm.tar.gz
  mkdir -p "$tmp/setup/archelon" "$tmp/setup/run"
  setup_script > "$tmp/setup/archelon-setup"; chmod 755 "$tmp/setup/archelon-setup"
  tz=$(readlink /etc/localtime 2>/dev/null | sed 's|.*/zoneinfo/||')
  locale=$(defaults read -g AppleLocale 2>/dev/null | sed -E 's/@.*//; s/$/.UTF-8/') || locale=en_US.UTF-8
  [[ $locale =~ ^[a-z]{2,3}_[A-Z]{2}\.UTF-8$ ]] || locale=en_US.UTF-8
  {
    printf 'VM_USER=%q\nVM_HOSTNAME=%q\nVM_TZ=%q\nVM_LOCALE=%q\n' "$VM_USER" \
      "$(vm_hostname)" "$tz" "$locale"
  } > "$tmp/setup/archelon/setup.conf"
  # In the setup image only (memory, then wiped from the disk); never written in clear to the disk.
  printf '%s' "$VM_PASSWORD" > "$tmp/setup/run/archelon-password"
  cp "$KEY.pub" "$tmp/setup/run/archelon-key.pub"
  # /run is a fresh tmpfs once setup starts: these go along to it.
  mkdir -p "$tmp/setup/archelon/run"
  mv "$tmp/setup/run/archelon-password" "$tmp/setup/run/archelon-key.pub" "$tmp/setup/archelon/run/"
  chmod 600 "$tmp/setup/archelon/run/archelon-password"
  rmdir "$tmp/setup/run"
  ( cd "$tmp/setup" && bsdtar -cf - --format newc --uid 0 --gid 0 --uname root --gname root . ) | gzip -1 > "$tmp/setup.cpio.gz"
  mcopy -i "$esp" "$tmp/rootfs.cpio.gz" ::/archelon-rootfs.cpio.gz
  mcopy -i "$esp" "$tmp/setup.cpio.gz" ::/archelon-setup.cpio.gz
  printf 'default setup.conf\ntimeout 0\nconsole-mode keep\n' > "$tmp/loader.conf"
  printf 'title   Archelon VM setup\nlinux   /Image\ninitrd  /archelon-rootfs.cpio.gz\ninitrd  /archelon-setup.cpio.gz\noptions rdinit=/archelon-setup console=tty0 console=ttyAMA0 loglevel=4\n' > "$tmp/setup.conf"
  mcopy -i "$esp" "$tmp/loader.conf" ::/loader/loader.conf
  mcopy -i "$esp" "$tmp/setup.conf" ::/loader/entries/setup.conf
  rm -rf "$tmp"
  ok "${VM_DISK_GB} GB disk (grows as it fills)"
}

# ---- UTM ---------------------------------------------------------------------

make_vm() {
  local mac id port native=false
  step "Making the VM in UTM"
  [[ $VM_RETINA = 1 ]] && native=true
  mac=$(printf '52:54:00:%02x:%02x:%02x' $((RANDOM % 256)) $((RANDOM % 256)) $((RANDOM % 256)))
  echo "$mac" > "$WORK/mac"
  # The serial console, on a port only this Mac can reach (tools/mac-vm.sh console).
  port=45450
  while nc -z 127.0.0.1 "$port" 2>/dev/null || grep -qx "$port" "$CACHE"/*/serial-port 2>/dev/null; do
    port=$((port + 1))
  done
  echo "$port" > "$WORK/serial-port"
  info "asking UTM (allow this terminal to control UTM if macOS asks)"
  # QEMU with Apple's hypervisor; a virtio GPU with OpenGL (VirGL, on Metal through ANGLE,
  # UTM's default renderer) and Vulkan (Venus); virtio disk and network; vmnet's shared
  # network, so the VM has its own address on the Mac.
  id=$(osa "tell application \"UTM\"
    set vm to make new virtual machine with properties {backend:qemu, configuration:{name:\"$VM_NAME\", ¬
      notes:\"Archelon (tools/mac-vm.sh). Arch Linux ARM, $VM_CPUS cores, $VM_RAM_GB GB.\", ¬
      architecture:\"aarch64\", machine:\"virt\", memory:$((VM_RAM_GB * 1024)), cpu cores:$VM_CPUS, ¬
      hypervisor:true, uefi:true, rng device:true, balloon device:false, ¬
      drives:{{interface:VirtIO, source:POSIX file \"$WORK/disk.img\", raw:true}}, ¬
      displays:{{hardware:\"virtio-gpu-gl-pci\", dynamic resolution:true, native resolution:$native}}, ¬
      network interfaces:{{hardware:\"virtio-net-pci\", mode:shared, address:\"$mac\"}}, ¬
      «property SrPt»:{{interface:tcp, port:$port}}}}
    get id of vm
  end tell") || die "UTM couldn't make the VM: $id"
  [[ $id =~ ^[0-9A-F-]{36}$ ]] || die "UTM couldn't make the VM: $id"
  echo "$id" > "$WORK/utm-id"
  rm -f "$WORK/disk.img"   # UTM keeps its own copy in the VM
  ok "$VM_NAME: $VM_CPUS cores, $VM_RAM_GB GB, virtio-gpu-gl ($( [[ $native = true ]] && echo Retina || echo 'half resolution'))"
}

# ---- in the VM -----------------------------------------------------------------

bootstrap() {
  step "Preparing Arch Linux ARM"
  # shellcheck disable=SC2016  # runs in the VM
  ssh_vm root bash -s "$VM_USER" <<'EOF' | sed 's/^/    /'
set -e
user=$1
# A lock left by an interrupted run (nothing else uses pacman here yet).
pgrep -x pacman >/dev/null || rm -f /var/lib/pacman/db.lck
pacman-key --init >/dev/null 2>&1
pacman-key --populate archlinuxarm >/dev/null 2>&1
sed -i -E 's/^#? *ParallelDownloads.*/ParallelDownloads = 10/' /etc/pacman.conf
pacman -Syu --noconfirm --needed sudo git rsync ufw >/dev/null
echo '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/10-wheel
# Unattended for the installer run only; removed straight after. (zz: sudo goes by the
# last rule that matches, so this must sort after 10-wheel.)
echo "$user ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/zz-archelon-vm-setup
chmod 440 /etc/sudoers.d/*
# Archelon's firewall turns away everything coming in; SSH from the Mac (the VM's gateway
# on UTM's shared network) stays open. ufw keeps the rule for when the installer enables it.
gw=$(ip route show default | awk '{print $3; exit}')
ufw allow from "$gw" to any port 22 proto tcp comment 'SSH from the Mac (tools/mac-vm.sh)' >/dev/null
echo "Arch Linux ARM up to date, sudo for $user, SSH from the Mac ($gw)"
EOF
}

copy_repo() {
  step "Copying this checkout into the VM"
  local skip=()
  # A git worktree's .git is a file pointing into the main checkout, on the Mac: useless
  # there, and git refuses to run under it.
  [[ -f $ROOT/.git ]] && skip=(--exclude=./.git)
  COPYFILE_DISABLE=1 tar -C "$ROOT" --exclude=./prebuilt ${skip[@]+"${skip[@]}"} -czf - . \
    | ssh_vm "$VM_USER" 'rm -rf ~/archelon && mkdir ~/archelon && tar -xzf - -C ~/archelon'
  ok "$(git -C "$ROOT" rev-parse --abbrev-ref HEAD 2>/dev/null) ($(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null)) in ~/archelon"
}

run_installer() {
  local name email status=0
  name=$(git config --get user.name 2>/dev/null || echo "$VM_USER")
  email=$(git config --get user.email 2>/dev/null || echo "$VM_USER@localhost")
  step "Running the Archelon installer in the VM"
  ssh_vm "$VM_USER" -t "cd ~/archelon && ARCHELON_GIT_NAME=$(printf %q "$name") ARCHELON_GIT_EMAIL=$(printf %q "$email") ./install.sh --yes ${ARCHELON_INSTALL_ARGS:-}" \
    || status=$?
  ssh_vm root 'rm -f /etc/sudoers.d/zz-archelon-vm-setup' || true
  ((status == 0)) || die "the installer failed in the VM (exit $status); see ~/.cache/archelon/ there (tools/mac-vm.sh ssh)"
}

# Straight into the desktop at start-up: the VM sits behind the Mac's own login, so the
# login screen only gets in the way. greetd runs this session once per boot; the login
# screen still comes back on logging out. (The installer rewrites greetd's config, so
# this is added again after every run.)
autologin_cmd() {
  printf '%s' "grep -q '^\[initial_session\]' /etc/greetd/config.toml || printf '\n[initial_session]\ncommand = \"/usr/local/bin/hypr-session\"\nuser = \"%s\"\n' '$VM_USER' >> /etc/greetd/config.toml"
}

finish_root_access() {
  ssh_vm root "$(autologin_cmd); rm -f /etc/sudoers.d/zz-archelon-vm-setup /root/.ssh/authorized_keys" || true
}

# ---- commands ------------------------------------------------------------------

cmd_create() {
  need_mac
  defaults_for_mac
  [[ -z $(vm_id) ]] || die "$VM_NAME already exists (tools/mac-vm.sh delete, or VM_NAME=Other)"
  if [[ -z ${VM_PASSWORD:-} ]]; then
    local again
    read -rsp "    Password for $VM_USER in the VM: " VM_PASSWORD; echo
    read -rsp "    Again: " again; echo
    [[ $VM_PASSWORD = "$again" ]] || die "the passwords don't match"
    [[ -n $VM_PASSWORD ]] || die "an empty password won't do"
  fi
  [[ -f $KEY ]] || ssh-keygen -q -t ed25519 -N '' -C "archelon-vm-$VM_NAME" -f "$KEY"
  fetch_alarm
  build_disk
  make_vm

  step "First boot: setting up the disk (about two minutes)"
  info "it powers off when done; its console follows (also in $WORK/setup.log)"
  vm_start
  wait_status started 60 || die "the VM didn't start (UTM shows why)"
  # Ends by itself when the VM stops.
  follow_console | tee "$WORK/setup.log" | sed -u "s/^/    ${D}│${O} /" &
  wait_status stopped 900 || die "setup didn't finish in 15 minutes (its console: $WORK/setup.log)"
  wait
  ! grep -q 'Archelon VM setup failed' "$WORK/setup.log" || die "setup failed (its console: $WORK/setup.log)"
  ok "Arch Linux ARM on the disk"
  install_archelon
}

# Arch Linux ARM, set up, to Archelon. Also resumes a create that stopped part-way.
install_archelon() {
  step "Starting it"
  [[ $(vm_status) = started ]] || vm_start
  wait_ssh root 300 || die "no SSH from the VM after 5 minutes (address: $(vm_ip || echo none))"
  ok "up at $(vm_ip)"
  bootstrap
  # The update brought a newer kernel: until it runs, no module (firewall, sound) can load.
  # shellcheck disable=SC2016  # runs in the VM
  if ! ssh_vm root 'test -d /usr/lib/modules/$(uname -r)'; then
    info "restarting into the updated kernel"
    ssh_vm root 'systemctl reboot' 2>/dev/null || true
    sleep 5
    wait_ssh root 300 || die "no SSH from the VM after restarting it"
  fi
  copy_repo
  run_installer
  finish_root_access

  step "Restarting into Archelon"
  ssh_vm "$VM_USER" 'sudo -n systemctl reboot' 2>/dev/null || ssh_vm "$VM_USER" -t 'sudo systemctl reboot' || true
  printf '\n  %sArchelon is starting in UTM.%s Log in as %s%s%s with your password.\n' "$B" "$O" "$B" "$VM_USER" "$O"
  printf '  %sssh: tools/mac-vm.sh ssh    again after changes: tools/mac-vm.sh sync%s\n\n' "$D" "$O"
}

cmd_sync() {
  need_mac
  defaults_for_mac
  copy_repo
  step "Running the installer again"
  # sudo is still signed in from the installer, in the same session.
  ssh_vm "$VM_USER" -t "cd ~/archelon && ./install.sh --yes ${ARCHELON_INSTALL_ARGS:-} && sudo sh -c $(printf %q "$(autologin_cmd)")"
}

cmd_delete() {
  need_mac
  local id; id=$(vm_id)
  [[ -n $id ]] || die "no VM called $VM_NAME was made by this tool"
  read -rp "    Delete the VM $VM_NAME and everything in it? [y/N] " a
  [[ $a =~ ^[Yy] ]] || exit 0
  [[ $(vm_status) = stopped ]] || { osa "tell application \"UTM\" to stop virtual machine id \"$id\" by force" >/dev/null; sleep 2; }
  osa "tell application \"UTM\" to delete virtual machine id \"$id\"" >/dev/null
  rm -f "$WORK/utm-id" "$WORK/mac" "$WORK/serial-port"
  ok "deleted"
}

# The serial console: boot messages and a login prompt, without the VM's window or network.
cmd_console() {
  local port
  port=$(cat "$WORK/serial-port" 2>/dev/null) || die "no VM called $VM_NAME was made by this tool"
  nc -z 127.0.0.1 "$port" 2>/dev/null || die "the VM isn't running (tools/mac-vm.sh start)"
  printf '%sSerial console of %s; Ctrl-] to leave. Press Enter for a login prompt.%s\n' "$D" "$VM_NAME" "$O"
  local saved; saved=$(stty -g)
  stty raw -echo
  # Ctrl-] ends it, as in telnet.
  { while IFS= read -rsn1 c; do [[ $c = $'\x1d' ]] && break; printf '%s' "${c:-$'\r'}"; done; } \
    | nc 127.0.0.1 "$port" || true
  stty "$saved"; echo
}

case ${1:-} in
  create) cmd_create ;;
  install) need_mac; defaults_for_mac; [[ -n $(vm_id) ]] || die "no VM called $VM_NAME (tools/mac-vm.sh create)"; install_archelon ;;
  sync)   cmd_sync ;;
  ssh)    shift; defaults_for_mac; if (($#)); then ssh_vm "$VM_USER" "$@"; else ssh_vm "$VM_USER" -t; fi ;;
  console) cmd_console ;;
  ip)     vm_ip || die "no address yet" ;;
  start)  vm_start ;;
  stop)   vm_stop ;;
  delete) cmd_delete ;;
  *)      sed -n '2,/^set -E/{/^set/d;s/^# \{0,1\}//;p;}' "$0"; exit 1 ;;
esac
