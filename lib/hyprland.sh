# shellcheck shell=bash
# Hyprland updates, made safe (archelon-update).
#
# Archelon's desktop is written against Hyprland's Lua API, and its titlebars are a
# plugin built for one Hyprland. A Hyprland release that changes either can leave you
# at a blank screen after the next login. So archelon-update only takes a Hyprland that
# an Archelon release has been tested with (packages/hyprland-tested.txt in the release
# it runs): a newer one waits, with Hyprland's own libraries, while every other package
# updates. The next Archelon release that lists it brings it in.
#
# After any upgrade it checks that Hyprland still starts (its libraries resolve) and that
# your config loads; and the titlebars are built for the new Hyprland ahead of the next
# login (archelon-titlebars prepare).

HYPRLAND_TESTED=${HYPRLAND_TESTED:-${ARCHELON_ROOT:-.}/packages/hyprland-tested.txt}

# "1:0.57.2-3" -> "0.57.2": the version without epoch or package release.
hyprland_upstream() { local v=${1#*:}; printf '%s\n' "${v%-*}"; }

# Is this Hyprland version (any pkgver form) in the tested list? A line may be a glob
# (0.57.*). With no list at all, everything is allowed (an older release has none).
hyprland_is_tested() {
  local v line
  [[ -f $HYPRLAND_TESTED ]] || return 0
  v=$(hyprland_upstream "$1")
  while IFS= read -r line; do
    line=${line%%#*}; line=${line//[[:space:]]/}
    [[ -n $line ]] || continue
    # shellcheck disable=SC2053  # the line is a glob on purpose
    [[ $v == $line ]] && return 0
  done <"$HYPRLAND_TESTED"
  return 1
}

# Hyprland and the libraries made for it, as installed: what waits together. Holding
# Hyprland while hyprutils or aquamarine moved on would break it just the same.
hyprland_family() {
  pacman -Qq 2>/dev/null | grep -E '^(hypr[a-z0-9-]*|aquamarine|xdg-desktop-portal-hyprland)$' || true
}

hyprland_installed() { pacman -Q hyprland 2>/dev/null | awk '{ print $2 }'; }
# What the (just synced) repos offer.
hyprland_offered() { pacman -Si hyprland 2>/dev/null | awk -F': ' '/^Version/ { print $2; exit }'; }

# Libraries Hyprland needs that aren't there (a held Hyprland whose other libraries
# moved on): prints them; exit 0 when it would start.
hyprland_missing_libs() {
  local bin
  bin=$(command -v Hyprland 2>/dev/null) || return 0
  ! ldd "$bin" 2>/dev/null | grep 'not found'
}

# Your config, checked by the installed Hyprland without touching the session: prints
# the errors; exit 0 when it loads.
hyprland_config_errors() {
  local cfg=${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua out
  [[ -f $cfg ]] && command -v Hyprland >/dev/null || return 0
  out=$(env -u HYPRLAND_INSTANCE_SIGNATURE timeout 60 Hyprland --verify-config -c "$cfg" 2>&1 \
        | sed -n '/Config parsing result/,$p' | tail -n +2)
  grep -qx 'config ok' <<<"$out" && return 0
  printf '%s\n' "$out" | grep -v '^[[:space:]]*$' | head -n 8
  return 1
}
