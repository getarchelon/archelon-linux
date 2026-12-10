# shellcheck shell=bash
# scope: system
# The Developer menu: type "dev " in Beacon (or search "Developer") for one-click installs
# of editors (VS Code, Zed, JetBrains Toolbox), runtimes (Node.js, Python + uv, Go, Rust,
# .NET), Docker and dev apps (CommandSlate, Bruno, DBeaver, glab, gh). This brings
# archelon-dev, which does the installing, its catalogue, and Archelon's zsh defaults,
# which now put mise's tools (Node.js) on the PATH.

bin=${ARCHELON_BIN:-/usr/local/bin}
share=${ARCHELON_SHARE:-/usr/share/archelon}
# A checkout run through distro-dev links these to the repo: left as they are.
[[ -L $bin/archelon-dev ]] || install_root_file system/usr/local/bin/archelon-dev "$bin/archelon-dev" 755
[[ -L $share/dev-menu.toml ]] || install_root_file packages/dev-menu.toml "$share/dev-menu.toml"
[[ -L $share/zshrc ]] || install_root_file system/usr/share/archelon/zshrc "$share/zshrc"
info "Developer menu: type \"dev \" in Beacon (Super + Space)"
