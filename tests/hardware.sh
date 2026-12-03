#!/usr/bin/env bash
# Hardware detection tests on made-up machines (fake /sys and /proc trees).
# Run: tests/hardware.sh
set -uo pipefail
ARCHELON_ROOT=$(cd "$(dirname "$0")/.." && pwd)
export ARCHELON_ROOT DRY_RUN=1
# shellcheck source=/dev/null
source "$ARCHELON_ROOT/lib/common.sh"
# shellcheck source=/dev/null
source "$ARCHELON_ROOT/lib/hardware.sh"

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
FAILS=0 COUNT=0

# machine NAME: start a fresh fake tree, then describe it with the helpers below.
machine() {
  HW_ROOT=$TMP/$1; export HW_ROOT
  mkdir -p "$HW_ROOT"/{proc,sys/bus/pci/devices}
  cpu GenuineIntel
}
cpu() { printf 'processor\t: 0\nvendor_id\t: %s\ncpu family\t: 6\nmodel\t\t: 140\n' "$1" > "$HW_ROOT/proc/cpuinfo"; }
# pci ADDR VENDOR DEVICE CLASS
pci() {
  local d=$HW_ROOT/sys/bus/pci/devices/$1; mkdir -p "$d"
  echo "$2" > "$d/vendor"; echo "$3" > "$d/device"; echo "$4" > "$d/class"
}

expect() {   # expect LABEL GOT WANT
  COUNT=$((COUNT + 1))
  if [[ $2 == "$3" ]]; then printf '  ok    %s\n' "$1"
  else printf '  FAIL  %s\n        got:  %s\n        want: %s\n' "$1" "$2" "$3"; FAILS=$((FAILS + 1)); fi
}

echo "== GPUs and CPU"
machine hybrid; pci 0000:00:02.0 0x8086 0x9a49 0x030000; pci 0000:01:00.0 0x10de 0x24dd 0x030200
pci 0000:00:14.0 0x8086 0xa0ed 0x0c0330
expect "Intel + NVIDIA laptop" "$(detect_gpus; gpu_summary)" "Intel+NVIDIA"
expect "  Intel CPU" "$(cpu_vendor)" GenuineIntel
machine amd-desktop; cpu AuthenticAMD; pci 0000:03:00.0 0x1002 0x744c 0x030000
expect "AMD desktop" "$(detect_gpus; gpu_summary)" "AMD"
expect "  AMD CPU" "$(cpu_vendor)" AuthenticAMD
machine vm; pci 0000:00:01.0 0x1af4 0x1050 0x030000
expect "virtio GPU" "$(detect_gpus; gpu_summary)" "virtio"
printf 'processor\t: 0\nBogoMIPS\t: 48.00\nCPU implementer\t: 0x61\n' > "$HW_ROOT/proc/cpuinfo"
expect "  ARM CPU: no vendor, no failure" "$(cpu_vendor; echo "rc=$?")" "rc=0"

echo "== NVIDIA driver choice"
machine rtx4060; pci 0000:01:00.0 0x10de 0x28e0 0x030000
expect "RTX 4060 -> open" "$(nvidia_driver)" open
machine gtx1060; pci 0000:01:00.0 0x10de 0x1c20 0x030200
expect "GTX 1060 -> legacy" "$(nvidia_driver)" legacy
machine gt630; pci 0000:01:00.0 0x10de 0x0f00 0x030000
expect "GT 630 -> nouveau" "$(nvidia_driver)" nouveau
machine two-cards; pci 0000:01:00.0 0x10de 0x0f00 0x030000; pci 0000:02:00.0 0x10de 0x2684 0x030000
expect "the newest card decides" "$(nvidia_driver)" open
machine nvidia-audio-only; pci 0000:01:00.1 0x10de 0x22bc 0x040300
expect "NVIDIA audio function isn't a GPU" "$(nvidia_driver)" nouveau

echo "== Secure Boot"
machine sb-on; mkdir -p "$HW_ROOT/sys/firmware/efi/efivars"
printf '\x06\x00\x00\x00\x01' > "$HW_ROOT/sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c"
expect "on" "$(secure_boot_on && echo yes || echo no)" yes
printf '\x06\x00\x00\x00\x00' > "$HW_ROOT/sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c"
expect "off" "$(secure_boot_on && echo yes || echo no)" no

echo
if ((FAILS)); then echo "$FAILS of $COUNT failed"; exit 1; fi
echo "all $COUNT passed"
