# shellcheck shell=bash
# Google Chrome, the default browser. Arch doesn't package it, so it's built from the
# AUR's google-chrome package, which only repackages Google's own download. Before
# building, the build script is checked: every download must come from dl.google.com
# and be checksum-verified. If that check or the build fails, Firefox is installed instead.

CHROME_AUR=https://aur.archlinux.org/google-chrome.git

chrome_pkgbuild_ok() {   # chrome_pkgbuild_ok DIR
  local dir=$1 urls
  # Every remote source, any architecture.
  urls=$(cd "$dir" && bash -c 'source PKGBUILD; printf "%s\n" "${source[@]}" "${source_x86_64[@]}"' 2>/dev/null \
    | grep -E '^[a-z+]+://' || true)
  [[ -n $urls ]] || { log "chrome: no remote sources found"; return 1; }
  if grep -vqE '^https://dl\.google\.com/' <<<"$urls"; then
    log "chrome: unexpected download source: $(grep -vE '^https://dl\.google\.com/' <<<"$urls")"
    return 1
  fi
  # The Chrome package itself must have a real checksum.
  if grep -qE "sha(256|512)sums_x86_64=\(['\"]?SKIP" "$dir/PKGBUILD" \
     || ! grep -qE "sha(256|512)sums_x86_64=\(['\"][0-9a-f]{64}" "$dir/PKGBUILD"; then
    log "chrome: no checksum for the Chrome package"
    return 1
  fi
}

# Build and install without `makepkg -s/-i`: makepkg runs `sudo -k pacman ...`, which throws
# away the installer's cached sudo login and asks for the password again behind the spinner,
# with output going to the log. So dependencies and the finished package go through as_root
# (cached sudo), and makepkg itself only builds.
build_chrome() {   # build_chrome DIR
  local dir=$1 deps pkgs
  deps=$(cd "$dir" && makepkg --printsrcinfo | awk '$1 ~ /^(make|check)?depends(_x86_64)?$/ {print $3}') || return 1
  if [[ -n $deps ]]; then
    # shellcheck disable=SC2086
    as_root pacman -S --needed --noconfirm --asdeps $deps || return 1
  fi
  (cd "$dir" && run makepkg --noconfirm) || return 1
  mapfile -t pkgs < <(cd "$dir" && for p in $(makepkg --packagelist); do [[ -f $p ]] && echo "$p"; done)
  (( ${#pkgs[@]} )) || return 1
  as_root pacman -U --needed --noconfirm "${pkgs[@]}"
}

install_browser() {
  step "Browser"
  # Google builds Chrome for x86_64 only; on ARM (Arch Linux ARM) the browser is Chromium,
  # Chrome's open-source base, from the official repos.
  if is_arm; then
    if [[ $DRY_RUN = 1 ]]; then
      info "[dry-run] would install chromium and make it the default browser"
      return 0
    fi
    as_root pacman -S --needed --noconfirm chromium
    set_default_browser chromium
    ok "Chromium with LastPass, set as default"
    return 0
  fi
  if has_pkg google-chrome; then
    set_default_browser
    ok "Google Chrome (already installed), with LastPass"
    return 0
  fi
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would build google-chrome from the AUR (sources checked: dl.google.com only)"
    info "[dry-run] and make it the default browser"
    return 0
  fi

  local tmp
  tmp=$(mktemp -d)
  if run git clone -q --depth 1 "$CHROME_AUR" "$tmp/google-chrome" \
     && chrome_pkgbuild_ok "$tmp/google-chrome" \
     && build_chrome "$tmp/google-chrome"; then
    rm -rf "$tmp"
    set_default_browser
    ok "Google Chrome with LastPass, set as default"
  else
    rm -rf "$tmp"
    warn "couldn't install Google Chrome (see the log); installing Firefox instead"
    as_root pacman -S --needed --noconfirm firefox
    ok "Firefox"
  fi
}

# LastPass: Chrome offers to turn the extension on the first time it starts (one click),
# and keeps it updated from the Chrome Web Store. Removable like any other extension.
add_lastpass() {   # add_lastpass [google-chrome|chromium]
  local dir=${1:-google-chrome}
  install_root_file system/usr/share/google-chrome/extensions/hdokiejnpimakedhajhdlcegeplioahd.json \
    "/usr/share/$dir/extensions/hdokiejnpimakedhajhdlcegeplioahd.json"
}

set_default_browser() {   # set_default_browser [google-chrome|chromium]
  local browser=${1:-google-chrome}
  add_lastpass "$browser"
  [[ $DRY_RUN = 1 ]] && return 0
  # A brand-new account has no ~/.config yet, and xdg-mime won't create it.
  mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}"
  browser_system_titlebar "$browser" || warn "$browser is open: its titlebar setting is left as it is"
  if has_cmd xdg-settings; then
    run xdg-settings set default-web-browser "$browser.desktop" || warn "couldn't make $browser the default browser"
  fi
  if has_cmd xdg-mime; then
    run xdg-mime default "$browser.desktop" \
      x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml || true
  fi
  return 0
}
