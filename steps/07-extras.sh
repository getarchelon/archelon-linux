# shellcheck shell=bash
# Optional app bundles (packages/extras-*.txt). Asked once, up front, so the rest
# of the install runs unattended.

EXTRA_NAMES=(dev creative office social gaming)
declare -A EXTRA_INFO=(
  [dev]="Docker, Zed, Go, Rust, Python + uv, mise, DBeaver, glab (more: \"dev \" in Beacon)"
  [creative]="OBS Studio, Kdenlive, Pinta, Kooha"
  [office]="LibreOffice, Obsidian, Xournal++"
  [social]="Signal, Spotify"
  [gaming]="Steam, gamemode, MangoHud"
)

choose_extras() {
  step "Extras"
  if [[ $EXTRAS_SET = 0 && ${ASSUME_YES:-0} != 1 && -t 0 ]]; then
    spin_stop
    local n
    printf '\n'
    for n in "${EXTRA_NAMES[@]}"; do
      printf '     %s%-9s%s %s%s%s\n' "$C_B" "$n" "$C_OFF" "$C_DIM" "${EXTRA_INFO[$n]}" "$C_OFF"
    done
    printf '\n'
    prompt EXTRAS "Add any? Type names separated by spaces, or press Enter for none:"
  fi
  # Normalise: commas or spaces, known names only, no repeats.
  local wanted=() x seen=" "
  for x in ${EXTRAS//,/ }; do
    x=${x,,}
    [[ -n ${EXTRA_INFO[$x]:-} ]] || { warn "unknown extra '$x' (choose from: ${EXTRA_NAMES[*]})"; continue; }
    [[ $seen == *" $x "* ]] && continue
    wanted+=("$x"); seen+="$x "
  done
  EXTRAS=${wanted[*]}
  export EXTRAS
  ok "${EXTRAS:-none}"
}

has_extra() { [[ " $EXTRAS " == *" $1 "* ]]; }
