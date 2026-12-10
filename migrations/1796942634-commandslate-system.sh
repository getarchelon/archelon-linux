# shellcheck shell=bash
# scope: system
# CommandSlate, the agentic workspace, comes with Archelon (x86_64): archelon-commandslate
# installs and configures it (the developer menu's CommandSlate entry runs it too), and
# archelon-session installs it at a login that's online when the install was offline.
# Your part (CommandSlate set up, or installed at your next login): the next migration.

bin=${ARCHELON_BIN:-/usr/local/bin}
[[ -f $ARCHELON_ROOT/system/usr/local/bin/archelon-commandslate ]] || exit 0
[[ -L $bin/archelon-commandslate ]] || install_root_file system/usr/local/bin/archelon-commandslate "$bin/archelon-commandslate" 755
[[ -L $bin/archelon-session ]] || install_root_file system/usr/local/bin/archelon-session "$bin/archelon-session" 755
# The assistants' guide, which now says where CommandSlate and Neovim's config live.
[[ -L /usr/share/archelon/AGENTS.md ]] || install_root_file system/usr/share/archelon/AGENTS.md /usr/share/archelon/AGENTS.md
info "CommandSlate: archelon-commandslate (install, configure)"
