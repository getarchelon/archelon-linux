//@ pragma Env QT_WAYLAND_DISABLE_WINDOWDECORATION=1
//@ pragma Env QSG_RENDER_LOOP=threaded
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Material
//@ pragma Env DMS_DISABLE_MATUGEN=1
//@ pragma Env ARCHELON_SHELL_GUEST=1
//@ pragma UseQApplication
//@ pragma AppId org.archelon.Files

// Archelon Files: the file manager. Its own process (archelon-files starts it, or asks the
// running one for another window), sharing the shell's look, theme and file browser.
// The theme is the shell's: read here, never generated (DMS_DISABLE_MATUGEN), so the two
// processes don't both write it; nor does Files write the shell's Hyprland config
// (ARCHELON_SHELL_GUEST).

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.DCommon.Common as DC
import qs.DCommon.FileBrowser
import qs.Modules.Files

ShellRoot {
    id: root

    property var windows: []

    Component.onCompleted: {
        DC.Style.theme = Theme;
        DC.Style.settings = SettingsData;
        DC.I18n.backend = I18n;
        DC.Paths.backend = Paths;
        DC.Log.backend = Log;
        DC.Host.cache = FilesApp;
        DC.Host.files = FilesService;
        DC.Host.ownWindowDecorations = true;
        void IconThemeService.ready;
        const start = (Quickshell.env("ARCHELON_FILES_OPEN") || "").split("\n").filter(p => p !== "");
        if (start.length === 0)
            openWindow("");
        for (const p of start)
            openWindow(p);
    }

    Component {
        id: windowComponent

        FilesWindow {}
    }

    // What archelon-files passes: a path, a file:// URI (from a desktop file's %U), trash:.
    function resolve(path) {
        const p = String(path || "").trim();
        if (p === "trash:")
            return FilesApp.trashFiles;
        if (p.startsWith("file://"))
            return FilePaths.fromUrl(p);
        return p;
    }

    function openWindow(path, tabs) {
        const w = windowComponent.createObject(root, {
            "startPath": resolve(path),
            "startTabs": tabs || []
        });
        w.closing.connect(() => {
            root.windows = root.windows.filter(x => x !== w);
            FilesApp.windowsOpen = root.windows.length;
            w.destroy();
            if (root.windows.length === 0 && FilesApp.running.length === 0)
                Qt.quit();
        });
        windows = windows.concat([w]);
        FilesApp.windowsOpen = windows.length;
        return w;
    }

    // The last window closed while a copy was still going: quit once it's done.
    Connections {
        target: FilesApp

        function onNewWindowRequested(path) {
            root.openWindow(path);
        }

        function onOperationsChanged() {
            if (root.windows.length === 0 && FilesApp.running.length === 0)
                Qt.quit();
        }
    }

    // archelon-files PATH  (and archelon-shell's "Show in folder"): through here when Files runs.
    IpcHandler {
        target: "files"

        function open(path: string): void {
            root.openWindow(path);
        }

        function reveal(path: string): void {
            root.openWindow(path);
        }

        function tab(path: string): void {
            const w = root.windows[root.windows.length - 1];
            if (w)
                w.newTab(root.resolve(path), true);
            else
                root.openWindow(path);
        }
    }
}
