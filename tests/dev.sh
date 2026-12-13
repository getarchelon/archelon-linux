#!/usr/bin/env bash
# archelon-dev (the Developer menu) against fake tools: the catalogue, list and its
# installed states, what install and remove would run, the AUR source check, and
# packages/extras-dev.txt agreeing with the catalogue. Nothing is installed.
# Run: tests/dev.sh
# shellcheck disable=SC2016  # the fake tools' scripts expand when they run
set -uo pipefail
ARCHELON_ROOT=$(cd "$(dirname "$0")/.." && pwd)
DEV=$ARCHELON_ROOT/system/usr/local/bin/archelon-dev
CATALOGUE=$ARCHELON_ROOT/packages/dev-menu.toml
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
FAILS=0 COUNT=0
expect() {   # expect LABEL GOT WANT
  COUNT=$((COUNT + 1))
  if [[ $2 == "$3" ]]; then printf '  ok    %s\n' "$1"
  else printf '  FAIL  %s\n        got:  %s\n        want: %s\n' "$1" "$2" "$3"; FAILS=$((FAILS + 1)); fi
}
flat() { tr '\n' ' ' | sed 's/ *$//'; }

# A fake machine: pacman knows the packages in $TMP/installed; other tools are made
# with `tool NAME SCRIPT`. Root commands go to $TMP/root.log through ARCHELON_SUDO.
fresh() {
  rm -rf "${TMP:?}/bin" "${TMP:?}/home" "$TMP/installed" "$TMP/root.log" "$TMP/user.log"
  mkdir -p "$TMP/bin" "$TMP/home"
  : > "$TMP/installed"
  tool pacman 'case $1 in
  -Q) shift; for p; do grep -qx "$p" "$T/installed" || exit 1; done ;;
  -T) shift; for p; do grep -qx "${p%%[<>=]*}" "$T/installed" || echo "$p"; done ;;
  *) echo "pacman $*" >> "$T/user.log" ;;
esac'
  tool log-sudo 'echo "$*" >> "$T/root.log"'
}
tool() {   # tool NAME BODY
  printf '#!/usr/bin/env bash\nT=%q\n%s\n' "$TMP" "$2" > "$TMP/bin/$1"
  chmod +x "$TMP/bin/$1"
}
installed() { printf '%s\n' "$@" >> "$TMP/installed"; }
dev() {
  env -i HOME="$TMP/home" PATH="$TMP/bin:/usr/bin:/bin" TMPDIR="$TMP" ARCHELON_DIR="$ARCHELON_ROOT" \
    ARCHELON_SUDO="$TMP/bin/log-sudo" ARCHELON_SHELL_DIR="$TMP/shell" ARCHELON_HELPER_DIR="$TMP/helpers" bash "$DEV" "$@"
}
state_of() { dev list | awk -F'\t' -v id="$1" '$1 == id {print $2}'; }

echo "== the catalogue"
fresh
expect "exactly these, in this order" "$(dev list | cut -f1 | flat)" \
  "vscode zed jetbrains-toolbox node python go rust dotnet docker commandslate bruno dbeaver glab gh"
expect "in four groups" "$(dev list | cut -f4 | uniq | flat)" "Editors Runtimes Containers Dev apps"
expect "every one recommended" "$(dev list | cut -f3 | sort -u | flat)" "recommended"
expect "GitHub CLI sits next to the GitLab CLI" "$(dev list | grep -A1 '^glab' | cut -f1 | flat)" "glab gh"
expect "every AUR package says where it may download from" \
  "$(awk '/^\[/{id=$0} /^aur = /{a[id]=1} /^aur_sources = /{s[id]=1} END{for (i in a) if (!s[i]) print i}' "$CATALOGUE")" ""
bad=$(ARCHELON_DEV_CATALOGUE=$TMP/bad.toml; printf '[x]\nname = "X"\nthis is wrong\n' > "$TMP/bad.toml"
      env -i HOME="$TMP/home" PATH="$TMP/bin:/usr/bin:/bin" ARCHELON_DEV_CATALOGUE="$ARCHELON_DEV_CATALOGUE" bash "$DEV" list 2>&1; echo "exit $?")
expect "a line it can't read stops it" "$(tail -1 <<<"$bad")" "exit 1"

echo "== list: what's installed"
fresh
expect "nothing installed: all missing, CommandSlate unavailable (no archelon-commandslate yet)" \
  "$(dev list | cut -f2 | sort | uniq -c | awk '{print $2 ":" $1}' | flat)" "missing:13 unavailable:1"
installed zed github-cli glab python uv mise rustup docker docker-compose
expect "a pacman app is installed when its packages are" "$(state_of zed) $(state_of gh) $(state_of python)" "installed installed installed"
expect "...all of them (Docker without buildx is missing)" "$(state_of docker)" "missing"
tool mise '[[ "$*" = "which node" ]] && exit 1; exit 0'
expect "Node.js: mise alone isn't enough" "$(state_of node)" "missing"
tool mise '[[ "$*" = "which node" ]] && { echo /home/me/.local/share/mise/installs/node/24/bin/node; exit 0; }; exit 0'
expect "...installed once mise has a global node" "$(state_of node)" "installed"
tool rustup 'echo "no toolchains installed"'
expect "Rust: rustup without a toolchain is missing" "$(state_of rust)" "missing"
tool rustup 'echo "stable-x86_64-unknown-linux-gnu (default)"'
expect "...with stable it's installed" "$(state_of rust)" "installed"
tool archelon-commandslate 'echo "archelon-commandslate $*" >> "$T/user.log"'
expect "CommandSlate: offered once archelon-commandslate is there" "$(state_of commandslate)" "missing"
mkdir -p "$TMP/home/.local/bin"; touch "$TMP/home/.local/bin/commandslate"
expect "...installed when archelon-commandslate's command is there (~/.local/bin not on PATH)" "$(state_of commandslate)" "installed"
rm "$TMP/home/.local/bin/commandslate"
mkdir -p "$TMP/home/.local/share/applications"; touch "$TMP/home/.local/share/applications/commandslate-react.desktop"
expect "...or its launcher entry" "$(state_of commandslate)" "installed"
rm "$TMP/home/.local/share/applications/commandslate-react.desktop"
tool commandslate-react 'exit 0'
expect "...or a package's commandslate-react" "$(state_of commandslate)" "installed"
out=$(dev remove --dry-run commandslate 2>&1)
expect "remove goes through archelon-commandslate remove" "$(grep -o 'archelon-commandslate remove' <<<"$out")" "archelon-commandslate remove"

echo "== list --json (Beacon reads it)"
fresh
json=$(dev list --json)
expect "it's JSON: 14 apps with what Beacon shows" \
  "$(python3 -c 'import json,sys; d=json.load(sys.stdin); print(len(d), sorted(d[0]), d[9]["state"], bool(d[9]["why"]))' <<<"$json")" \
  "14 ['group', 'icon', 'id', 'name', 'recommended', 'state', 'summary', 'why'] unavailable True"
expect "...recommended is a boolean" "$(python3 -c 'import json,sys; print({a["recommended"] for a in json.load(sys.stdin)})' <<<"$json")" "{True}"

echo "== install (a dry run: nothing changes)"
fresh
installed github-cli
out=$(dev install --dry-run zed gh 2>&1)
expect "one pacman call, as root, for what's missing" "$(grep -o '(root) pacman.*' <<<"$out")" "(root) pacman -S --needed --noconfirm zed"
expect "...an installed one is skipped" "$(grep -c 'GitHub CLI: already installed' <<<"$out")" "1"
out=$(dev install --dry-run --reinstall gh 2>&1)
expect "--reinstall installs it again" "$(grep -o '(root) pacman.*' <<<"$out")" "(root) pacman -S --noconfirm github-cli"
out=$(dev install --dry-run --recommended 2>&1)
expect "--recommended: every repo package not installed, in one go" "$(grep -o '(root) pacman -S --needed --noconfirm zed.*' <<<"$out")" \
  "(root) pacman -S --needed --noconfirm zed mise python uv go rustup docker docker-compose docker-buildx dbeaver glab"
expect "...the AUR ones built, with their download hosts" "$(grep -o 'git clone [^;]*' <<<"$out" | flat)" \
  "git clone https://aur.archlinux.org/visual-studio-code-bin.git git clone https://aur.archlinux.org/jetbrains-toolbox.git git clone https://aur.archlinux.org/dotnet-core-bin.git git clone https://aur.archlinux.org/bruno-bin.git"
expect "...Node.js: the LTS through mise, with corepack" "$(grep -oE 'mise (use|exec) .*' <<<"$out" | flat)" \
  "mise use -g node@lts mise exec -- npm install -g corepack mise exec -- corepack enable"
expect "...Rust: the stable toolchain" "$(grep -c 'rustup default stable' <<<"$out")" "1"
expect "...Docker: its socket on, and the sudo wrapper and archelon-docker-sudoless" \
  "$(grep -oE '\(root\) (systemctl .*|install -Dm755 .*/(docker|archelon-docker-sudoless) .*)' <<<"$out" \
     | sed -E 's#install -Dm755 .*/([^ /]+) /.*#install -Dm755 \1#' | flat)" \
  "(root) install -Dm755 docker (root) install -Dm755 archelon-docker-sudoless (root) systemctl enable --now docker.socket"
expect "...VS Code gets the Archelon theme" "$(grep -c 'code --install-extension .*dms-theme.vsix' <<<"$out")" "1"
expect "...CommandSlate is left out while it can't be installed" "$(grep -c "CommandSlate: Not available yet" <<<"$out")" "1"
tool archelon-commandslate 'exit 0'
expect "...and goes through archelon-commandslate install when it can" \
  "$(dev install --dry-run commandslate 2>&1 | grep -o 'archelon-commandslate install')" "archelon-commandslate install"
dev install nonsense >/dev/null 2>&1
expect "an unknown app: exit 2" "$?" "2"
dev install >/dev/null 2>&1
expect "nothing named: exit 2" "$?" "2"
expect "everything installed: nothing to do" "$(installed zed; dev install zed 2>&1 | head -1 | sed 's/^ *//')" "✓ Zed: already installed"

echo "== install from the AUR (fake git and makepkg)"
fresh
tool git 'mkdir -p "${@: -1}"; touch "${@: -1}/PKGBUILD"'
tool makepkg 'case $1 in
  --printsrcinfo) cat "$T/srcinfo" ;;
  --packagelist) echo "$PWD/pkg-1-1-x86_64.pkg.tar.zst" ;;
  *) touch "$PWD/pkg-1-1-x86_64.pkg.tar.zst" ;;
esac'
installed base-devel git gtk3
srcinfo() { printf 'pkgbase = jetbrains-toolbox\n\tdepends = gtk3\n\tdepends = nss>=3\n\tdepends = org.freedesktop.secrets\n%s\npkgname = jetbrains-toolbox\n' "$1" > "$TMP/srcinfo"; }
srcinfo $'\tsource = https://download.jetbrains.com/toolbox/t.tar.gz\n\tsource = icon.svg\n\tb2sums = abc\n\tb2sums = def'
installed org.freedesktop.secrets
out=$(dev install jetbrains-toolbox 2>&1); st=$?
expect "allowed hosts: built and installed" "$st $(grep -c 'pacman -U --noconfirm .*pkg-1-1-x86_64.pkg.tar.zst' "$TMP/root.log")" "0 1"
expect "...only what's missing installed to build it (versions dropped)" "$(grep -- '--asdeps' "$TMP/root.log")" "pacman -S --needed --noconfirm --asdeps nss"
fresh
tool git 'mkdir -p "${@: -1}"; touch "${@: -1}/PKGBUILD"'
tool makepkg 'case $1 in --printsrcinfo) cat "$T/srcinfo" ;; *) touch "$T/built" ;; esac'
installed base-devel git
srcinfo $'\tsource = https://download.jetbrains.com/toolbox/t.tar.gz\n\tsource_x86_64 = x.tar.gz::https://evil.example/t.tar.gz\n\tb2sums = abc'
out=$(dev install jetbrains-toolbox 2>&1); st=$?
expect "a download from another host: refused, not built" "$st $(grep -c 'downloads from somewhere unexpected: https://evil.example/t.tar.gz' <<<"$out") $([[ -e $TMP/built ]] && echo built || echo none)" "1 1 none"
srcinfo $'\tsource = http://download.jetbrains.com/toolbox/t.tar.gz\n\tb2sums = abc'
expect "...plain http too" "$(dev install jetbrains-toolbox 2>&1 | grep -c 'somewhere unexpected')" "1"
srcinfo $'\tsource = https://download.jetbrains.com/toolbox/t.tar.gz\n\tb2sums = SKIP'
expect "...and a skipped checksum" "$(dev install jetbrains-toolbox 2>&1 | grep -c 'skips a checksum')" "1"
expect "...nothing went to pacman as root" "$(cat "$TMP/root.log" 2>/dev/null)" ""
# A split package (.NET): its parts need each other, which pacman -U installs together.
fresh
tool git 'mkdir -p "${@: -1}"; touch "${@: -1}/PKGBUILD"'
tool makepkg 'case $1 in
  --printsrcinfo) cat "$T/srcinfo" ;;
  --packagelist) for p in dotnet-host-bin dotnet-runtime-bin dotnet-sdk-bin; do echo "$PWD/$p-11-1-x86_64.pkg.tar.zst"; done ;;
  *) for p in dotnet-host-bin dotnet-runtime-bin dotnet-sdk-bin; do touch "$PWD/$p-11-1-x86_64.pkg.tar.zst"; done ;;
esac'
installed base-devel git glibc
printf '%s\n' 'pkgbase = dotnet-core-bin' $'\tsource_x86_64 = https://builds.dotnet.microsoft.com/dotnet/Sdk/11.0.100/sdk.tar.gz' \
  $'\tsha512sums_x86_64 = abc' 'pkgname = dotnet-host-bin' $'\tdepends = glibc' $'\tprovides = dotnet-host=11.0.0' \
  'pkgname = dotnet-runtime-bin' $'\tdepends = dotnet-host>=11.0.0' $'\tdepends = icu' \
  'pkgname = dotnet-sdk-bin' $'\tdepends = dotnet-runtime-bin' $'\tdepends = icu' > "$TMP/srcinfo"
out=$(dev install dotnet 2>&1); st=$?
expect "a split package: only outside needs installed first" "$(grep -- '--asdeps' "$TMP/root.log")" "pacman -S --needed --noconfirm --asdeps icu"
expect "...then all its parts in one pacman -U" "$st $(grep -o 'pacman -U .*' "$TMP/root.log" | grep -o '[a-z-]*-11-1' | flat)" \
  "0 dotnet-host-bin-11-1 dotnet-runtime-bin-11-1 dotnet-sdk-bin-11-1"
installed dotnet-sdk-bin dotnet-runtime-bin aspnet-runtime-bin dotnet-host-bin dotnet-targeting-pack-bin
expect "...installed only when every part is" "$(state_of dotnet)" "missing"
installed aspnet-targeting-pack-bin
expect "...as it is now" "$(state_of dotnet)" "installed"

echo "== remove (a dry run)"
fresh
installed python uv rustup docker docker-compose docker-buildx
out=$(dev remove --dry-run python 2>&1)
expect "Python + uv: uv goes, Python stays (Archelon uses it)" "$(grep -o '(root) pacman.*' <<<"$out") / $(grep -c 'python stays' <<<"$out")" "(root) pacman -Rns uv / 1"
out=$(dev remove --dry-run --yes docker 2>&1)
expect "Docker: its service off, then its packages" "$(grep -o '(root) .*' <<<"$out" | flat)" \
  "(root) systemctl disable --now docker.socket docker.service (root) pacman -Rns --noconfirm docker docker-compose docker-buildx"
tool mise 'exit 0'
out=$(dev remove --dry-run node 2>&1)
expect "Node.js: off mise's global tools, mise stays" "$(grep -o 'mise unuse.*' <<<"$out") / $(grep -c pacman <<<"$out")" "mise unuse -g node / 0"

echo "== packages/extras-dev.txt (install.sh --with=dev) and the catalogue"
pkgs() { sed -e 's/#.*//' -e 's/[[:space:]]*$//' -e '/^$/d' "$ARCHELON_ROOT/packages/$1.txt"; }
menu=$(awk -F'"' '/^pacman = /{print $2}' "$CATALOGUE" | tr ' ' '\n' | sort -u)
extras=$(pkgs extras-dev | sort -u)
apps=$(pkgs apps | sort -u)
expect "every repo package in the menu comes with --with=dev (or is preinstalled)" \
  "$(comm -23 <(echo "$menu") <(sort -u <(echo "$extras") <(echo "$apps")) | flat)" ""
expect "--with=dev adds nothing the menu doesn't offer but lazydocker" "$(comm -13 <(echo "$menu") <(echo "$extras") | flat)" "lazydocker"

echo
shellcheck_ok=1
if command -v shellcheck >/dev/null; then
  shellcheck -x -s bash "$DEV" >/dev/null 2>&1 || shellcheck_ok=0
  expect "archelon-dev is shellcheck clean" "$shellcheck_ok" "1"
fi
echo
if ((FAILS)); then echo "$FAILS of $COUNT failed"; exit 1; fi
echo "all $COUNT passed"
