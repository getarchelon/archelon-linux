// Keeps the login screen (greeter.qml) looking like your desktop: your wallpaper, colour
// and picture, copied to /var/lib/archelon/greeter/<you>/, which the login screen can read
// (your home is private to you). That folder is made for each person by the installer;
// where it's missing, nothing is written and the login screen keeps Archelon's look.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services

Scope {
    id: root

    readonly property string user: Quickshell.env("USER") || UserInfoService.username
    readonly property string dir: user ? "/var/lib/archelon/greeter/" + user : ""
    readonly property string wallpaper: Theme.wallpaperPath || ""
    readonly property string accent: "" + Theme.primary
    readonly property string avatar: (PortalService.profileImage || "").startsWith("/") ? PortalService.profileImage : ""

    onWallpaperChanged: settle.restart()
    onAccentChanged: settle.restart()
    onAvatarChanged: settle.restart()

    // Colours settle a moment after a wallpaper change; write once they have.
    Timer {
        id: settle
        interval: 3000
        onTriggered: {
            if (root.dir === "" || root.wallpaper === "")
                return;
            if (sync.running) {
                settle.restart();
                return;
            }
            sync.running = true;
        }
    }

    Process {
        id: sync
        command: ["sh", "-c", `
d=$1 wall=$2 accent=$3 avatar=$4
[ -d "$d" ] && [ -w "$d" ] || exit 0
image() { case $1 in *.png|*.PNG|*.jpg|*.JPG|*.jpeg|*.JPEG|*.webp|*.WEBP) [ -r "$1" ] ;; *) return 1 ;; esac; }
put() { cmp -s -- "$1" "$d/$2" 2>/dev/null || { cp -f -- "$1" "$d/$2.new" && chmod 644 "$d/$2.new" && mv -f "$d/$2.new" "$d/$2"; }; }
backdrop="" haswall=false hasavatar=false
case $wall in
  "#"*) backdrop=$wall ;;
  *) image "$wall" && put "$wall" wallpaper && haswall=true ;;
esac
[ -n "$avatar" ] && image "$avatar" && put "$avatar" avatar && hasavatar=true
$haswall || rm -f "$d/wallpaper"
$hasavatar || rm -f "$d/avatar"
printf '{"accent": "%s", "backdrop": "%s", "wallpaper": %s, "avatar": %s, "stamp": %s}\\n' \\
  "$accent" "$backdrop" "$haswall" "$hasavatar" "$(date +%s)" >"$d/look.json.new" &&
  chmod 644 "$d/look.json.new" && mv -f "$d/look.json.new" "$d/look.json"
`, "sh", root.dir, root.wallpaper, root.accent, root.avatar]
    }

    Component.onCompleted: settle.restart()
}
