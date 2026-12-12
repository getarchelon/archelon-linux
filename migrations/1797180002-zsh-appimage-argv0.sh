# shellcheck shell=bash
# scope: system
# Archelon's zsh defaults drop an AppImage's ARGV0 (inside CommandSlate, mise failed at
# every prompt: "CommandSlate.AppImage is not a valid shim") and the PATH entries of
# AppImages that have closed. New terminals pick it up.

share=/usr/share/archelon
[[ -L $share/zshrc ]] || install_root_file system/usr/share/archelon/zshrc "$share/zshrc"
exit 0
