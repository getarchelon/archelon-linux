# Hardware detection: GPUs and CPU vendor from /sys and /proc, for picking Arch's own
# driver and microcode packages. Sourced. lspci is never used: it reads PCI config
# space, and that wakes a runtime-suspended discrete GPU. HW_ROOT points the scan at a
# fake tree (tests).
# shellcheck shell=bash

# Display controllers by vendor, as PCI addresses (e.g. 0000:00:02.0).
INTEL_GPUS=() NVIDIA_GPUS=() AMD_GPUS=() VIRTIO_GPUS=() OTHER_GPUS=()

detect_gpus() {
  INTEL_GPUS=() NVIDIA_GPUS=() AMD_GPUS=() VIRTIO_GPUS=() OTHER_GPUS=()
  local d class vendor
  for d in "${HW_ROOT:-}"/sys/bus/pci/devices/*; do
    [[ -r $d/class ]] || continue
    class=$(<"$d/class") vendor=$(<"$d/vendor")
    # 0x0300 VGA, 0x0302 3D controller, 0x0380 other display controller
    [[ $class == 0x0300* || $class == 0x0302* || $class == 0x0380* ]] || continue
    case $vendor in
      0x8086) INTEL_GPUS+=("${d##*/}") ;;
      0x10de) NVIDIA_GPUS+=("${d##*/}") ;;
      0x1002) AMD_GPUS+=("${d##*/}") ;;
      0x1af4) VIRTIO_GPUS+=("${d##*/}") ;;  # a VM's virtio GPU (QEMU, UTM)
      *)      OTHER_GPUS+=("${d##*/}") ;;   # VMware, ...
    esac
  done
}

gpu_summary() {
  local parts=()
  ((${#INTEL_GPUS[@]}))  && parts+=("Intel")
  ((${#AMD_GPUS[@]}))    && parts+=("AMD")
  ((${#NVIDIA_GPUS[@]})) && parts+=("NVIDIA")
  ((${#VIRTIO_GPUS[@]})) && parts+=("virtio")
  ((${#OTHER_GPUS[@]}))  && parts+=("other")
  ((${#parts[@]})) || parts=("none detected")
  local IFS=+; echo "${parts[*]}"
}

# CPU vendor from /proc/cpuinfo: GenuineIntel, AuthenticAMD, ... Nothing on ARM, which
# has no vendor_id line.
cpu_vendor() {
  local key val
  while IFS=: read -r key val; do
    [[ $key == vendor_id* ]] && { printf '%s' "${val# }"; return 0; }
  done < "${HW_ROOT:-}/proc/cpuinfo"
  return 0
}

# NVIDIA driver, from the newest NVIDIA GPU's PCI device ID (it rises with each generation):
#   open     0x1e00 and up: Turing (RTX 20, GTX 16) and newer, run by nvidia-open
#   legacy   0x1340-0x1dff: Maxwell, Pascal, Volta, which nvidia-open has never supported
#   nouveau  anything older
nvidia_driver() {
  local d top=0 dev
  detect_gpus
  for d in "${NVIDIA_GPUS[@]}"; do
    dev=$(<"${HW_ROOT:-}/sys/bus/pci/devices/$d/device")
    ((dev > top)) && top=$((dev))
  done
  if ((top >= 0x1e00)); then echo open
  elif ((top >= 0x1340)); then echo legacy
  else echo nouveau
  fi
}

# Secure Boot on in the firmware: unsigned DKMS/NVIDIA modules won't load. The variable's
# fifth byte (after four bytes of attributes) is 1 when it is on.
secure_boot_on() {
  local f b
  for f in "${HW_ROOT:-}"/sys/firmware/efi/efivars/SecureBoot-*; do
    [[ -r $f ]] || continue
    b=$(od -An -tu1 -j4 -N1 "$f" 2>/dev/null)
    ((b == 1)) && return 0
  done
  return 1
}
