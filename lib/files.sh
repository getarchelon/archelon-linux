# shellcheck shell=bash
# Sourced by lib/common.sh, and by the migration that brings Files to installs whose
# running updater loaded an older lib/common.sh.

# Archelon Files, the file manager: its command, the helper that does its copying, moving,
# trashing and searching (files-op), and its desktop entry. Its window is files.qml in
# Archelon Shell's build.
install_files_app() {
  install_root_file system/usr/local/bin/archelon-files /usr/local/bin/archelon-files 755
  install_root_file system/usr/local/lib/archelon/files-op /usr/local/lib/archelon/files-op 755
  install_root_file system/usr/local/share/applications/org.archelon.Files.desktop \
    /usr/local/share/applications/org.archelon.Files.desktop
}

# Folders open in Files: from the browser's downloads, other apps, xdg-open.
files_default_for_folders() {
  [[ $DRY_RUN == 1 ]] && return 0
  has_cmd xdg-mime || return 0
  xdg-mime default org.archelon.Files.desktop inode/directory
}
