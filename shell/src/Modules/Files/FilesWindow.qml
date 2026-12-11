pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.DCommon.Common as DC
import qs.DCommon.Widgets
import qs.DCommon.FileBrowser

// One Files window: the sidebar, a header with navigation, search and views, tabs (each can
// be split in two), and a status line. Every action is in the menus and on a key; the
// keys are listed with Ctrl + ? (or F1).
FloatingWindow {
    id: win

    property string startPath: ""
    property var startTabs: []

    // How folders are shown: the same for every tab of the window, remembered between runs.
    readonly property string bucket: "files"
    property string viewMode: "list"
    property string sortKey: "name"
    property bool sortDescending: false
    property bool showHidden: false
    property bool showPreview: false
    property bool showSidebar: true
    property int gridZoom: FileBrowserMetrics.defaultGridZoom
    property int listZoom: FileBrowserMetrics.defaultListZoom
    property var columnWidths: ({})
    property real previewWidth: 0
    property bool _restoring: true

    property int currentTab: 0
    readonly property var currentPage: tabRepeater.count > currentTab ? tabRepeater.itemAt(currentTab) : null
    readonly property var view: currentPage ? currentPage.activeView : null
    readonly property string currentPath: view ? view.path : ""
    property bool searching: false
    // The window you're in (FloatingWindow has no "active" of its own).
    readonly property bool isActive: content.Window.active

    // Minimise, maximise and close belong to floating windows (every other floating
    // window has them in its titlebar). Tiled, the layout and Super + Q do that, so the
    // header shows none. user/classic.lua writes the mode of the workspace in front.
    property bool floatingDesktop: false

    FileView {
        id: desktopModeFile

        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/archelon-desktop-mode"
        watchChanges: true
        printErrors: false
        onFileChanged: desktopModeFile.reload()
        onLoaded: win.floatingDesktop = desktopModeFile.text().trim() === "classic"
        onLoadFailed: win.floatingDesktop = false
    }

    readonly property var _screen: screen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)

    signal closing

    title: (view ? view.title + " — " : "") + I18n.tr("Files")
    implicitWidth: Math.min(FilesApp.windowState.width || 1180, (_screen?.width ?? 1600) * 0.9)
    implicitHeight: Math.min(FilesApp.windowState.height || 760, (_screen?.height ?? 1000) * 0.88)
    minimumSize: Qt.size(560, 380)
    color: "transparent"
    visible: true

    onClosed: closeWindow()

    function closeWindow() {
        FilesApp.saveWindowState({
            "width": Math.round(width),
            "height": Math.round(height)
        });
        visible = false;
        closing();
    }

    Component.onCompleted: {
        const saved = FileBrowserSettings.load(bucket);
        viewMode = saved.viewMode || "list";
        sortKey = saved.sortKey;
        sortDescending = saved.sortDesc;
        gridZoom = saved.gridZoom;
        listZoom = saved.listZoom;
        showSidebar = saved.showSidebar;
        showPreview = saved.showPreview && FilesApp.fileBrowserSettings?.files?.showPreview === true;
        showHidden = saved.showHidden ?? false;
        columnWidths = FilesApp.fileBrowserSettings?.files?.columnWidths ?? ({});
        _restoring = false;
        const tabs = startTabs.length > 0 ? startTabs : [startPath || ""];
        for (const p of tabs)
            tabModel.append({
                "startPath": p
            });
        currentTab = 0;
        startFocus.start();
    }

    // The folder takes the keys from the start (once the window is up).
    Timer {
        id: startFocus

        interval: 150
        onTriggered: win.focusView()
    }

    function persist(patch) {
        if (!_restoring)
            FileBrowserSettings.save(bucket, patch);
    }

    function setViewMode(m) {
        viewMode = m;
        persist({
            "viewMode": m
        });
    }

    function setSort(key, desc) {
        sortKey = key;
        sortDescending = desc;
        persist({
            "sortKey": key,
            "sortDesc": desc
        });
    }

    function setZoom(forMode, level) {
        if (forMode === "grid") {
            gridZoom = level;
            persist({
                "gridZoom": level
            });
        } else {
            listZoom = level;
            persist({
                "listZoom": level
            });
        }
    }

    function setColumnWidth(id, w) {
        const next = Object.assign({}, columnWidths);
        next[id] = w;
        columnWidths = next;
        persist({
            "columnWidths": next
        });
    }

    function setShowHidden(v) {
        showHidden = v;
        persist({
            "showHidden": v
        });
    }

    function setShowPreview(v) {
        showPreview = v;
        persist({
            "showPreview": v
        });
    }

    function setShowSidebar(v) {
        showSidebar = v;
        persist({
            "showSidebar": v
        });
    }

    function notify(text) {
        toast.show(text, false);
    }

    // -------------------------------------------------------------- tabs
    function newTab(path, focusIt) {
        tabModel.insert(currentTab + 1, {
            "startPath": path || (view ? view.folder : "") || FilesApp.home
        });
        if (focusIt !== false)
            currentTab = currentTab + 1;
    }

    function closeTab(index) {
        if (tabModel.count <= 1) {
            closeWindow();
            return;
        }
        const i = index === undefined ? currentTab : index;
        tabModel.remove(i);
        if (currentTab >= tabModel.count)
            currentTab = tabModel.count - 1;
        else if (i < currentTab)
            currentTab--;
        focusView();
    }

    function selectTab(i) {
        if (i >= 0 && i < tabModel.count) {
            currentTab = i;
            focusView();
        }
    }

    function focusView() {
        Qt.callLater(() => {
            if (view)
                view.browser.focusBody();
        });
    }

    function go(path) {
        if (view)
            view.go(path);
        focusView();
    }

    // -------------------------------------------------------------- drops
    function dropPaths(drop) {
        const out = [];
        for (const u of drop.urls || []) {
            const p = FilePaths.fromUrl(String(u));
            if (p !== "")
                out.push(p);
        }
        return out;
    }

    // The disk a path is on (as far as Files knows its drives): moving within one is a
    // move; onto another, a copy (hold Shift to move, Ctrl to copy).
    function diskOf(path) {
        let best = "/";
        for (const d of FilesApp.devices)
            if (d.mountpoint && (path === d.mountpoint || path.startsWith(d.mountpoint + "/")) && d.mountpoint.length > best.length)
                best = d.mountpoint;
        return best;
    }

    function dropInto(dest, drop) {
        const paths = dropPaths(drop);
        if (paths.length === 0 || dest === "")
            return;
        let kind;
        if (drop.proposedAction === Qt.CopyAction && (drop.supportedActions & Qt.MoveAction) && drop.source === null)
            kind = diskOf(paths[0]) === diskOf(dest) ? "move" : "copy";
        else if (drop.proposedAction === Qt.CopyAction)
            kind = "copy";
        else
            kind = diskOf(paths[0]) === diskOf(dest) ? "move" : "copy";
        drop.accept(kind === "move" ? Qt.MoveAction : Qt.CopyAction);
        FilesApp.transfer(kind, dest, paths);
    }

    // -------------------------------------------------------------- actions
    function cut() {
        if (view && !view.inTrash)
            FilesApp.setClipboard("cut", view.targets());
    }

    function copy() {
        if (view)
            FilesApp.setClipboard("copy", view.targets());
    }

    function paste(into) {
        const dest = into || (view ? view.folder : "");
        if (dest !== "")
            FilesApp.paste(dest);
    }

    function trashSelection(forever) {
        if (!view)
            return;
        const paths = view.targets();
        if (paths.length === 0)
            return;
        if (forever || view.inTrash) {
            confirm.ask(paths.length === 1 ? I18n.tr("Delete “%1” for good?").arg(FilePaths.baseName(paths[0])) : I18n.tr("Delete %1 items for good?").arg(paths.length), I18n.tr("They won't go to the Trash, and can't be brought back."), I18n.tr("Delete"), () => FilesApp.deleteForever(paths));
            return;
        }
        FilesApp.trash(paths);
    }

    function confirmEmptyTrash() {
        confirm.ask(I18n.tr("Empty the Trash?"), I18n.tr("Everything in it is deleted for good."), I18n.tr("Empty Trash"), () => FilesApp.emptyTrash());
    }

    function renameSelection() {
        if (!view || view.virtualPlace && !view.search)
            return;
        const t = view.targets();
        if (t.length === 1)
            view.browser.beginRename(t[0]);
    }

    function duplicate() {
        if (!view)
            return;
        const t = view.targets();
        if (t.length > 0)
            FilesApp.transfer("copy", FilePaths.parentOf(t[0]), t);
    }

    function newFolder() {
        if (!view || view.folder === "")
            return;
        const dir = view.folder;
        nameDialog.ask(I18n.tr("New Folder"), I18n.tr("Folder name"), I18n.tr("New Folder"), I18n.tr("Create"), false, name => FilesApp.makeFolder(dir, name, made => view.browser.reveal([made])));
    }

    function newFile() {
        if (!view || view.folder === "")
            return;
        const dir = view.folder;
        nameDialog.ask(I18n.tr("New File"), I18n.tr("File name"), I18n.tr("Untitled.txt"), I18n.tr("Create"), true, name => FilesApp.makeFile(dir, name, made => view.browser.reveal([made])));
    }

    function compressSelection() {
        if (!view)
            return;
        const t = view.targets();
        if (t.length === 0)
            return;
        const base = t.length === 1 ? FilePaths.baseName(t[0]) : FilePaths.baseName(FilePaths.parentOf(t[0])) || I18n.tr("Archive");
        nameDialog.ask(I18n.tr("Compress"), I18n.tr("Archive name (.zip, .tar.gz, .tar.xz, .7z…)"), base + ".zip", I18n.tr("Compress"), true, name => FilesApp.compress(t, FilePaths.join(FilePaths.parentOf(t[0]), name)));
    }

    function extractSelection() {
        if (!view)
            return;
        const t = view.targets().filter(p => FilesApp.isArchive(p));
        if (t.length > 0)
            FilesApp.extract(t);
    }

    function showProperties() {
        if (!view)
            return;
        const entries = view.targetEntries();
        if (entries.length > 0) {
            properties.show(entries);
            return;
        }
        if (view.folder === "")
            return;
        FilesService.stat(view.folder, result => {
            if (result.entry)
                properties.show([result.entry]);
        });
    }

    function openWithDialog() {
        if (!view)
            return;
        const t = view.targetEntries().filter(e => !e.isDir);
        if (t.length > 0)
            openWith.show(t.map(e => e.path));
    }

    function toggleSplit() {
        if (currentPage)
            currentPage.setSplit(!currentPage.split);
    }

    function startSearch() {
        searching = true;
        searchField.text = view?.search?.text ?? "";
        searchField.forceActiveFocus();
        searchField.selectAll();
    }

    function stopSearch() {
        searching = false;
        searchTimer.stop();
        if (view && view.search)
            view.browser.back();
        focusView();
    }

    function selectAll() {
        if (view)
            view.browser.selection.selectAll(view.browser.directory.entries);
    }

    function invertSelection() {
        if (view)
            view.browser.selection.invert(view.browser.directory.entries);
    }

    // -------------------------------------------------------------- menus
    property var menuView: null
    property var menuEntry: null
    property string menuFolder: ""

    function showItemMenu(v, entry, x, y) {
        menuView = v;
        menuEntry = entry;
        itemMenu.openAt(x, y);
    }

    function showBackgroundMenu(v, x, y) {
        menuView = v;
        backgroundMenu.openAt(x, y);
    }

    function showFolderMenu(v, path, x, y) {
        menuView = v;
        menuFolder = path;
        folderMenu.openAt(x, y);
    }

    // -------------------------------------------------------------- the window
    WindowBlur {
        targetWindow: win
        blurWidth: win.visible ? win.width : 0
        blurHeight: win.visible ? win.height : 0
        blurRadius: DC.Style.windowRadius
    }

    Rectangle {
        anchors.fill: parent
        radius: DC.Style.windowRadius
        color: DC.Style.floatingWindowSurface
    }

    FloatingWindowControls {
        id: controls

        targetWindow: win
    }

    FocusScope {
        id: content

        readonly property bool isFloatingWindowSurface: true

        anchors.fill: parent
        focus: true

        Keys.onPressed: event => win.handleKey(event)

        // The sidebar ---------------------------------------------------------------
        Rectangle {
            id: sidebarPane

            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            width: win.showSidebar && win.width >= 700 ? 236 : 0
            visible: width > 0
            color: DC.Style.withAlpha(DC.Style.surfaceContainerLow, 0.55)
            topLeftRadius: DC.Style.windowRadius
            bottomLeftRadius: DC.Style.windowRadius

            Behavior on width {
                NumberAnimation {
                    duration: DC.Style.shorterDuration
                    easing.type: Easing.OutCubic
                }
            }

            MouseArea {
                id: sidebarDrag

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: header.height
                onPressed: controls.tryStartMove()
                onDoubleClicked: controls.tryToggleMaximize()
            }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: DC.Style.spacingL
                anchors.verticalCenter: sidebarDrag.verticalCenter
                spacing: DC.Style.spacingS

                Rectangle {
                    width: 28
                    height: 28
                    radius: 9
                    anchors.verticalCenter: parent.verticalCenter
                    color: DC.Style.primaryContainer

                    DIcon {
                        anchors.centerIn: parent
                        name: "folder_open"
                        size: 18
                        filled: true
                        color: DC.Style.onPrimaryContainer
                    }
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.tr("Files")
                    font.pixelSize: DC.Style.fontSizeLarge
                    font.weight: DC.Style.fontWeightMedium
                    color: DC.Style.surfaceText
                }
            }

            FilesSidebar {
                anchors.top: sidebarDrag.bottom
                anchors.bottom: storage.top
                anchors.left: parent.left
                anchors.right: parent.right
                win: win
                currentPath: win.currentPath
                onPlaceSelected: path => win.go(path)
                onPlaceTabRequested: path => win.newTab(path, false)
                onBookmarkMenuRequested: (b, x, y) => {
                    win.menuFolder = b.path;
                    bookmarkMenu.bookmark = b;
                    bookmarkMenu.openAt(x, y);
                }
                onDeviceMenuRequested: (d, x, y) => {
                    deviceMenu.device = d;
                    deviceMenu.openAt(x, y);
                }
            }

            // How full the disk you're looking at is.
            Item {
                id: storage

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: freeSpace.capacity > 0 ? 64 : 0
                visible: height > 0

                Column {
                    anchors.fill: parent
                    anchors.margins: DC.Style.spacingL
                    anchors.topMargin: DC.Style.spacingS
                    spacing: DC.Style.spacingXS

                    StyledText {
                        width: parent.width
                        text: I18n.tr("%1 free of %2").arg(FileFormat.size(freeSpace.free)).arg(FileFormat.size(freeSpace.capacity))
                        font.pixelSize: DC.Style.fontSizeSmall
                        color: DC.Style.surfaceTextSecondary
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        width: parent.width
                        height: 6
                        radius: 3
                        color: DC.Style.withAlpha(DC.Style.surfaceText, 0.1)

                        Rectangle {
                            readonly property real used: freeSpace.capacity > 0 ? 1 - freeSpace.free / freeSpace.capacity : 0

                            width: parent.width * used
                            height: parent.height
                            radius: 3
                            color: used > 0.9 ? DC.Style.error : DC.Style.primary

                            Behavior on width {
                                NumberAnimation {
                                    duration: DC.Style.shortDuration
                                }
                            }
                        }
                    }
                }
            }
        }

        // The header ----------------------------------------------------------------
        Item {
            id: main

            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: sidebarPane.right
            anchors.right: parent.right

            component HeaderButton: DActionButton {
                buttonSize: 34
                iconSize: DC.Style.iconSizeMedium
                iconColor: DC.Style.surfaceText
                anchors.verticalCenter: parent?.verticalCenter
            }

            Item {
                id: header

                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 56

                MouseArea {
                    anchors.fill: parent
                    onPressed: controls.tryStartMove()
                    onDoubleClicked: controls.tryToggleMaximize()
                }

                Row {
                    id: leftTools

                    anchors.left: parent.left
                    anchors.leftMargin: DC.Style.spacingM
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    HeaderButton {
                        iconName: win.showSidebar ? "left_panel_close" : "left_panel_open"
                        tooltipText: I18n.tr("Sidebar (F9)")
                        onClicked: win.setShowSidebar(!win.showSidebar)
                    }

                    HeaderButton {
                        iconName: "arrow_back"
                        enabled: win.view?.browser.canGoBack ?? false
                        opacity: enabled ? 1 : 0.38
                        tooltipText: I18n.tr("Back (Alt + ←)")
                        onClicked: win.view.browser.back()
                    }

                    HeaderButton {
                        iconName: "arrow_forward"
                        enabled: win.view?.browser.canGoForward ?? false
                        opacity: enabled ? 1 : 0.38
                        tooltipText: I18n.tr("Forward (Alt + →)")
                        onClicked: win.view.browser.forward()
                    }

                    HeaderButton {
                        iconName: "arrow_upward"
                        enabled: (win.view?.browser.canGoUp ?? false) && !(win.view?.virtualPlace ?? true) && !(win.view?.inTrash ?? false)
                        opacity: enabled ? 1 : 0.38
                        tooltipText: I18n.tr("Enclosing folder (Alt + ↑)")
                        onClicked: win.view.browser.up()
                    }
                }

                StyledText {
                    anchors.left: leftTools.right
                    anchors.leftMargin: DC.Style.spacingM
                    anchors.right: searchBox.left
                    anchors.rightMargin: DC.Style.spacingM
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !win.searching && width > 80
                    text: win.view?.title ?? ""
                    font.pixelSize: DC.Style.fontSizeLarge + 1
                    font.weight: DC.Style.fontWeightMedium
                    color: DC.Style.surfaceText
                    elide: Text.ElideRight
                }

                Item {
                    id: searchBox

                    anchors.right: rightTools.left
                    anchors.rightMargin: DC.Style.spacingS
                    anchors.verticalCenter: parent.verticalCenter
                    width: win.searching ? Math.min(420, header.width - leftTools.width - rightTools.width - 80) : 0
                    height: 38
                    clip: true

                    Behavior on width {
                        NumberAnimation {
                            duration: DC.Style.shorterDuration
                            easing.type: Easing.OutCubic
                        }
                    }

                    DSearchField {
                        id: searchField

                        anchors.fill: parent
                        visible: parent.width > 40
                        fieldHeight: 38
                        placeholderText: I18n.tr("Search in %1 and its folders").arg(win.view?.search ? win.view.placeName(win.view.search.dir) : win.view?.title ?? "")
                        onTextChanged: {
                            if (win.searching && inputFocused)
                                searchTimer.restart();
                        }
                        onAccepted: {
                            searchTimer.stop();
                            win.view?.runSearch(text);
                            win.focusView();
                        }
                        Keys.onEscapePressed: event => {
                            event.accepted = true;
                            win.stopSearch();
                        }
                        Keys.onDownPressed: event => {
                            event.accepted = true;
                            win.focusView();
                        }
                    }
                }

                Timer {
                    id: searchTimer

                    interval: 350
                    onTriggered: {
                        if (searchField.text.trim().length >= 2 || searchField.text.trim() === "")
                            win.view?.runSearch(searchField.text);
                    }
                }

                Row {
                    id: rightTools

                    anchors.right: windowButtons.left
                    anchors.rightMargin: DC.Style.spacingS
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    HeaderButton {
                        iconName: win.searching ? "search_off" : "search"
                        tooltipText: I18n.tr("Search (Ctrl + F)")
                        onClicked: win.searching ? win.stopSearch() : win.startSearch()
                    }

                    // List, grid, columns: one segmented control.
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: viewRow.width + 6
                        height: 36
                        radius: 18
                        color: DC.Style.withAlpha(DC.Style.surfaceText, 0.06)

                        Row {
                            id: viewRow

                            anchors.centerIn: parent
                            spacing: 2

                            Repeater {
                                model: [
                                    {
                                        "mode": "list",
                                        "icon": "view_list",
                                        "tip": I18n.tr("List (Ctrl + 1)")
                                    },
                                    {
                                        "mode": "grid",
                                        "icon": "grid_view",
                                        "tip": I18n.tr("Icons (Ctrl + 2)")
                                    },
                                    {
                                        "mode": "columns",
                                        "icon": "view_column",
                                        "tip": I18n.tr("Columns (Ctrl + 3)")
                                    }
                                ]

                                DActionButton {
                                    required property var modelData

                                    buttonSize: 30
                                    iconSize: 18
                                    iconName: modelData.icon
                                    iconFilled: win.viewMode === modelData.mode
                                    iconColor: win.viewMode === modelData.mode ? DC.Style.onPrimary : DC.Style.surfaceText
                                    backgroundColor: win.viewMode === modelData.mode ? DC.Style.primary : "transparent"
                                    tooltipText: modelData.tip
                                    onClicked: win.setViewMode(modelData.mode)
                                }
                            }
                        }
                    }

                    HeaderButton {
                        id: sortButton

                        iconName: "sort"
                        tooltipText: I18n.tr("Sort")
                        onClicked: {
                            const p = sortButton.mapToItem(null, 0, sortButton.height + 4);
                            sortMenu.openAt(Math.min(p.x, win.width - sortMenu.width - 8), p.y);
                        }
                    }

                    HeaderButton {
                        id: menuButton

                        iconName: "more_vert"
                        tooltipText: I18n.tr("Menu")
                        onClicked: {
                            const p = menuButton.mapToItem(null, 0, menuButton.height + 4);
                            mainMenu.openAt(Math.min(p.x, win.width - mainMenu.width - 8), p.y);
                        }
                    }
                }

                Row {
                    id: windowButtons

                    anchors.right: parent.right
                    anchors.rightMargin: visible ? DC.Style.spacingM : DC.Style.spacingS
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    visible: win.floatingDesktop
                    width: visible ? implicitWidth : 0

                    component WindowButton: DActionButton {
                        buttonSize: 26
                        iconSize: 16
                        iconColor: DC.Style.surfaceText
                        backgroundColor: DC.Style.withAlpha(DC.Style.surfaceText, 0.08)
                        anchors.verticalCenter: parent?.verticalCenter
                    }

                    WindowButton {
                        iconName: "minimize"
                        tooltipText: I18n.tr("Minimise")
                        onClicked: Quickshell.execDetached(["hyprctl", "eval", 'require("user.classic").minimize()'])
                    }

                    WindowButton {
                        iconName: "crop_square"
                        tooltipText: I18n.tr("Maximise")
                        onClicked: controls.tryToggleMaximize()
                    }

                    WindowButton {
                        iconName: "close"
                        tooltipText: I18n.tr("Close")
                        onClicked: win.closeWindow()
                    }
                }
            }

            // Tabs ----------------------------------------------------------------------
            Item {
                id: tabBar

                anchors.top: header.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: DC.Style.spacingM
                anchors.rightMargin: DC.Style.spacingM
                height: tabModel.count > 1 ? 38 : 0
                visible: height > 0
                clip: true

                Behavior on height {
                    NumberAnimation {
                        duration: DC.Style.shorterDuration
                        easing.type: Easing.OutCubic
                    }
                }

                Row {
                    id: tabRow

                    height: 32
                    spacing: 4
                    readonly property real tabWidth: Math.max(110, Math.min(240, (tabBar.width - newTabButton.width - 8) / Math.max(1, tabModel.count) - spacing))

                    Repeater {
                        model: tabModel

                        Rectangle {
                            id: tabChip

                            required property int index
                            readonly property bool current: index === win.currentTab
                            readonly property var page: tabRepeater.count > index ? tabRepeater.itemAt(index) : null

                            width: tabRow.tabWidth
                            height: 32
                            radius: 10
                            color: current ? DC.Style.floatingWindowNestedSurface : tabHover.hovered ? DC.Style.withAlpha(DC.Style.surfaceText, 0.06) : "transparent"
                            border.width: current ? 1 : 0
                            border.color: DC.Style.withAlpha(DC.Style.outline, 0.25)

                            HoverHandler {
                                id: tabHover
                            }

                            TapHandler {
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                onTapped: (point, button) => button === Qt.MiddleButton ? win.closeTab(tabChip.index) : win.selectTab(tabChip.index)
                            }

                            DropArea {
                                anchors.fill: parent
                                onEntered: win.selectTab(tabChip.index)
                            }

                            DIcon {
                                id: tabIcon

                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                name: tabChip.page?.activeView?.inTrash ? "delete" : tabChip.page?.activeView?.search ? "search" : tabChip.page?.split ? "vertical_split" : "folder"
                                size: 16
                                filled: tabChip.current
                                color: tabChip.current ? DC.Style.primary : DC.Style.surfaceTextSecondary
                            }

                            StyledText {
                                anchors.left: tabIcon.right
                                anchors.leftMargin: 8
                                anchors.right: tabClose.left
                                anchors.rightMargin: 4
                                anchors.verticalCenter: parent.verticalCenter
                                text: tabChip.page?.activeView?.title ?? ""
                                font.pixelSize: DC.Style.fontSizeSmall + 1
                                font.weight: tabChip.current ? DC.Style.fontWeightMedium : Font.Normal
                                color: tabChip.current ? DC.Style.surfaceText : DC.Style.surfaceTextSecondary
                                elide: Text.ElideRight
                            }

                            DActionButton {
                                id: tabClose

                                anchors.right: parent.right
                                anchors.rightMargin: 4
                                anchors.verticalCenter: parent.verticalCenter
                                buttonSize: 22
                                iconSize: 14
                                iconName: "close"
                                iconColor: DC.Style.surfaceTextSecondary
                                opacity: tabHover.hovered ? 1 : 0
                                enabled: tabHover.hovered
                                onClicked: win.closeTab(tabChip.index)
                            }
                        }
                    }
                }

                DActionButton {
                    id: newTabButton

                    anchors.left: tabRow.right
                    anchors.leftMargin: 4
                    anchors.verticalCenter: tabRow.verticalCenter
                    buttonSize: 28
                    iconSize: 18
                    iconName: "add"
                    iconColor: DC.Style.surfaceTextSecondary
                    tooltipText: I18n.tr("New tab (Ctrl + T)")
                    onClicked: win.newTab("", true)
                }
            }

            // The folders -----------------------------------------------------------------
            ListModel {
                id: tabModel
            }

            Item {
                id: pages

                anchors.top: tabBar.bottom
                anchors.topMargin: tabBar.visible ? DC.Style.spacingS : 0
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: statusBar.top
                anchors.leftMargin: DC.Style.spacingM
                anchors.rightMargin: DC.Style.spacingM

                Repeater {
                    id: tabRepeater

                    model: tabModel

                    Item {
                        id: page

                        required property int index
                        required property string startPath
                        property bool split: false
                        property int activeSide: 0
                        readonly property var activeView: split && activeSide === 1 && rightLoader.item ? rightLoader.item : leftView

                        function setSplit(on) {
                            split = on;
                            activeSide = on ? 1 : 0;
                            win.focusView();
                        }

                        anchors.fill: parent
                        visible: index === win.currentTab
                        focus: visible

                        FilesView {
                            id: leftView

                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            width: page.split ? (parent.width - DC.Style.spacingS) / 2 : parent.width
                            win: win
                            startPath: page.startPath
                            active: page.activeSide === 0
                            split: page.split
                            focus: page.activeSide === 0
                            onActivated: page.activeSide = 0
                        }

                        Loader {
                            id: rightLoader

                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            width: (parent.width - DC.Style.spacingS) / 2
                            active: page.split
                            focus: page.activeSide === 1

                            sourceComponent: FilesView {
                                win: win
                                startPath: leftView.path
                                active: page.activeSide === 1
                                split: true
                                focus: true
                                onActivated: page.activeSide = 1
                            }
                        }
                    }
                }
            }

            // The status line ---------------------------------------------------------------
            Item {
                id: statusBar

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 34

                StyledText {
                    anchors.left: parent.left
                    anchors.leftMargin: DC.Style.spacingL + 2
                    anchors.right: statusRight.left
                    anchors.verticalCenter: parent.verticalCenter
                    font.pixelSize: DC.Style.fontSizeSmall
                    color: DC.Style.surfaceTextSecondary
                    elide: Text.ElideRight
                    text: {
                        const v = win.view;
                        if (!v)
                            return "";
                        const total = v.browser.directory.total;
                        const n = v.selectedPaths.length;
                        const items = total === 1 ? I18n.tr("1 item") : I18n.tr("%1 items").arg(total);
                        if (n === 0)
                            return items + (v.browser.directory.hiddenCount > 0 && !win.showHidden ? I18n.tr(" (%1 hidden)").arg(v.browser.directory.hiddenCount) : "");
                        const bytes = v.browser.body.selectedBytes();
                        return I18n.tr("%1 of %2 selected").arg(n).arg(items) + (bytes > 0 ? " · " + FileFormat.size(bytes) : "");
                    }
                }

                Row {
                    id: statusRight

                    anchors.right: parent.right
                    anchors.rightMargin: DC.Style.spacingL
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: DC.Style.spacingM

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: FilesApp.clipPaths.length > 0
                        text: (FilesApp.clipMode === "cut" ? I18n.tr("%1 to move") : I18n.tr("%1 to copy")).arg(FilesApp.clipPaths.length === 1 ? "1" : FilesApp.clipPaths.length) + " · " + I18n.tr("Ctrl + V pastes")
                        font.pixelSize: DC.Style.fontSizeSmall
                        color: DC.Style.primary
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: freeSpace.capacity > 0 && !sidebarPane.visible
                        text: I18n.tr("%1 free").arg(FileFormat.size(freeSpace.free))
                        font.pixelSize: DC.Style.fontSizeSmall
                        color: DC.Style.surfaceTextSecondary
                    }
                }
            }
        }

        // Copies and moves under way, bottom right.
        FilesOperations {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: DC.Style.spacingL
            anchors.bottomMargin: 44
        }

        FilesToast {
            id: toast

            anchors.horizontalCenter: main.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 48
        }

        Connections {
            target: FilesApp

            function onToastRequested(text, canUndo) {
                if (win.isActive || FilesApp.windowsOpen === 1)
                    toast.show(text, canUndo);
            }
        }
    }

    // How much room is left on the disk in view.
    QtObject {
        id: freeSpace

        property real free: 0
        property real capacity: 0
        property string path: win.view && !win.view.virtualPlace ? win.view.path : FilesApp.home

        onPathChanged: freeTimer.restart()
    }

    Timer {
        id: freeTimer

        interval: 150
        repeat: false
        onTriggered: Proc.runCommand("files-df-" + win, ["df", "-B1", "--output=avail,size", "--", freeSpace.path], output => {
            const nums = (output || "").trim().split("\n").pop().trim().split(/\s+/).map(Number);
            if (nums.length === 2 && !isNaN(nums[0])) {
                freeSpace.free = nums[0];
                freeSpace.capacity = nums[1];
            }
        }, 0)
    }

    Timer {
        interval: 10000
        repeat: true
        running: win.visible
        onTriggered: freeTimer.restart()
    }

    // -------------------------------------------------------------- keys
    function handleKey(event) {
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
        const alt = (event.modifiers & Qt.AltModifier) !== 0;
        const v = view;
        const k = event.key;
        let handled = true;
        if (ctrl && !alt) {
            switch (k) {
            case Qt.Key_T:
                newTab("", true);
                break;
            case Qt.Key_W:
                closeTab();
                break;
            case Qt.Key_Q:
                closeWindow();
                break;
            case Qt.Key_N:
                if (shift)
                    newFolder();
                else
                    FilesApp.newWindowRequested(v ? v.folder : "");
                break;
            case Qt.Key_Tab:
            case Qt.Key_Backtab:
                selectTab((currentTab + (shift || k === Qt.Key_Backtab ? -1 : 1) + tabModel.count) % tabModel.count);
                break;
            case Qt.Key_PageDown:
                selectTab((currentTab + 1) % tabModel.count);
                break;
            case Qt.Key_PageUp:
                selectTab((currentTab - 1 + tabModel.count) % tabModel.count);
                break;
            case Qt.Key_1:
                setViewMode("list");
                break;
            case Qt.Key_2:
                setViewMode("grid");
                break;
            case Qt.Key_3:
                setViewMode("columns");
                break;
            case Qt.Key_L:
                v?.browser.editPath();
                break;
            case Qt.Key_F:
                startSearch();
                break;
            case Qt.Key_H:
                setShowHidden(!showHidden);
                break;
            case Qt.Key_A:
                if (shift)
                    invertSelection();
                else
                    selectAll();
                break;
            case Qt.Key_I:
                showProperties();
                break;
            case Qt.Key_C:
                if (shift)
                    FilesApp.copyText(v ? v.targets().join("\n") || v.folder : "");
                else
                    copy();
                break;
            case Qt.Key_X:
                cut();
                break;
            case Qt.Key_V:
                paste();
                break;
            case Qt.Key_Z:
                FilesApp.undo();
                break;
            case Qt.Key_D:
                if (v && v.folder !== "")
                    FilesApp.addBookmark(v.targets().length === 1 && v.targetEntries()[0].isDir ? v.targets()[0] : v.folder);
                break;
            case Qt.Key_R:
                v?.browser.refresh();
                break;
            case Qt.Key_Plus:
            case Qt.Key_Equal:
                v?.browser.body.zoomBy(1);
                break;
            case Qt.Key_Minus:
                v?.browser.body.zoomBy(-1);
                break;
            case Qt.Key_Question:
            case Qt.Key_Slash:
                shortcuts.opened = true;
                break;
            case Qt.Key_Return:
            case Qt.Key_Enter:
                if (v)
                    v.openEntries(v.targetEntries(), true);
                break;
            default:
                handled = false;
            }
        } else if (alt && !ctrl) {
            if (k >= Qt.Key_1 && k <= Qt.Key_9)
                selectTab(k === Qt.Key_9 ? tabModel.count - 1 : k - Qt.Key_1);
            else if (k === Qt.Key_Left)
                v?.browser.back();
            else if (k === Qt.Key_Right)
                v?.browser.forward();
            else if (k === Qt.Key_Up && !(v?.virtualPlace ?? true))
                v.browser.up();
            else if (k === Qt.Key_Down && v)
                v.openSelection();
            else if (k === Qt.Key_Home)
                go(FilesApp.home);
            else if (k === Qt.Key_Return || k === Qt.Key_Enter)
                showProperties();
            else
                handled = false;
        } else {
            switch (k) {
            case Qt.Key_Return:
            case Qt.Key_Enter:
                if (v && v.browser.selection.count > 0)
                    v.openSelection();
                else
                    handled = false;
                break;
            case Qt.Key_Delete:
                trashSelection(shift);
                break;
            case Qt.Key_F2:
                renameSelection();
                break;
            case Qt.Key_F3:
                toggleSplit();
                break;
            case Qt.Key_F4:
                if (v && v.folder !== "")
                    FilesApp.terminalHere(v.folder);
                break;
            case Qt.Key_F5:
                v?.browser.refresh();
                break;
            case Qt.Key_F9:
                setShowSidebar(!showSidebar);
                break;
            case Qt.Key_F1:
                shortcuts.opened = true;
                break;
            case Qt.Key_Tab:
                if (currentPage && currentPage.split) {
                    currentPage.activeSide = 1 - currentPage.activeSide;
                    focusView();
                } else {
                    handled = false;
                }
                break;
            case Qt.Key_Escape:
                if (searching)
                    stopSearch();
                else
                    handled = false;
                break;
            case Qt.Key_Backspace:
                if (v && !v.virtualPlace)
                    v.browser.up();
                else
                    handled = false;
                break;
            default:
                handled = false;
            }
        }
        if (handled)
            event.accepted = true;
    }

    // -------------------------------------------------------------- menus
    component Separator: Rectangle {
        width: parent?.width ?? 0
        height: 9
        color: "transparent"

        Rectangle {
            anchors.centerIn: parent
            width: parent.width - 16
            height: 1
            color: DC.Style.withAlpha(DC.Style.outline, 0.2)
        }
    }

    component MenuItem: FileMenuItem {
        property string shortcut: ""

        StyledText {
            anchors.right: parent.right
            anchors.rightMargin: DC.Style.spacingM
            anchors.verticalCenter: parent.verticalCenter
            visible: parent.shortcut !== ""
            text: parent.shortcut
            font.pixelSize: DC.Style.fontSizeSmall
            color: DC.Style.surfaceTextSecondary
        }
    }

    FileMenu {
        id: itemMenu

        anchorItem: content
        width: 270

        readonly property var e: win.menuEntry
        readonly property var v: win.menuView
        readonly property bool many: (v?.selectedPaths.length ?? 0) > 1
        readonly property bool inTrash: v?.inTrash ?? false

        MenuItem {
            visible: !itemMenu.inTrash
            iconName: "open_in_new"
            text: itemMenu.e?.isDir && !itemMenu.many ? I18n.tr("Open") : I18n.tr("Open")
            shortcut: "Enter"
            onClicked: {
                itemMenu.close();
                itemMenu.v.openSelection();
            }
        }

        MenuItem {
            visible: !itemMenu.inTrash && (itemMenu.e?.isDir ?? false)
            iconName: "tab"
            text: I18n.tr("Open in New Tab")
            shortcut: "Ctrl + Enter"
            onClicked: {
                itemMenu.close();
                itemMenu.v.openEntries(itemMenu.v.targetEntries().filter(x => x.isDir), true);
            }
        }

        MenuItem {
            visible: !itemMenu.inTrash && (itemMenu.e?.isDir ?? false) && !itemMenu.many
            iconName: "open_in_browser"
            text: I18n.tr("Open in New Window")
            onClicked: {
                itemMenu.close();
                FilesApp.newWindowRequested(itemMenu.e.path);
            }
        }

        MenuItem {
            visible: !itemMenu.inTrash && !(itemMenu.e?.isDir ?? true)
            iconName: "apps"
            text: I18n.tr("Open With…")
            onClicked: {
                itemMenu.close();
                win.openWithDialog();
            }
        }

        MenuItem {
            visible: itemMenu.v?.search !== null && itemMenu.v?.search !== undefined || (itemMenu.v?.inRecent ?? false)
            iconName: "folder_open"
            text: I18n.tr("Show in Folder")
            onClicked: {
                itemMenu.close();
                const target = itemMenu.e.path;
                win.stopSearch();
                Qt.callLater(() => win.view.browser.reveal([target]));
            }
        }

        MenuItem {
            visible: itemMenu.inTrash
            iconName: "restore_from_trash"
            text: I18n.tr("Restore")
            onClicked: {
                itemMenu.close();
                FilesApp.restore(itemMenu.v.targets().map(p => FilePaths.baseName(p)));
            }
        }

        Separator {}

        MenuItem {
            visible: !itemMenu.inTrash
            iconName: "content_cut"
            text: I18n.tr("Cut")
            shortcut: "Ctrl + X"
            onClicked: {
                itemMenu.close();
                win.cut();
            }
        }

        MenuItem {
            visible: !itemMenu.inTrash
            iconName: "content_copy"
            text: I18n.tr("Copy")
            shortcut: "Ctrl + C"
            onClicked: {
                itemMenu.close();
                win.copy();
            }
        }

        MenuItem {
            visible: !itemMenu.inTrash && (itemMenu.e?.isDir ?? false) && !itemMenu.many && FilesApp.clipPaths.length > 0
            iconName: "content_paste"
            text: I18n.tr("Paste Into Folder")
            onClicked: {
                itemMenu.close();
                win.paste(itemMenu.e.path);
            }
        }

        MenuItem {
            visible: !itemMenu.inTrash && !itemMenu.many
            iconName: "edit"
            text: I18n.tr("Rename…")
            shortcut: "F2"
            onClicked: {
                itemMenu.close();
                win.renameSelection();
            }
        }

        MenuItem {
            visible: !itemMenu.inTrash
            iconName: "file_copy"
            text: I18n.tr("Duplicate")
            onClicked: {
                itemMenu.close();
                win.duplicate();
            }
        }

        Separator {
            visible: !itemMenu.inTrash
        }

        MenuItem {
            visible: !itemMenu.inTrash
            iconName: "folder_zip"
            text: I18n.tr("Compress…")
            onClicked: {
                itemMenu.close();
                win.compressSelection();
            }
        }

        MenuItem {
            visible: !itemMenu.inTrash && FilesApp.isArchive(itemMenu.e?.path ?? "")
            iconName: "unarchive"
            text: I18n.tr("Extract Here")
            onClicked: {
                itemMenu.close();
                win.extractSelection();
            }
        }

        MenuItem {
            visible: !itemMenu.inTrash && (itemMenu.e?.isDir ?? false) && !itemMenu.many
            iconName: FilesApp.isBookmarked(itemMenu.e?.path ?? "") ? "bookmark_remove" : "bookmark_add"
            text: FilesApp.isBookmarked(itemMenu.e?.path ?? "") ? I18n.tr("Remove from Sidebar") : I18n.tr("Add to Sidebar")
            shortcut: "Ctrl + D"
            onClicked: {
                itemMenu.close();
                if (FilesApp.isBookmarked(itemMenu.e.path))
                    FilesApp.removeBookmark(itemMenu.e.path);
                else
                    FilesApp.addBookmark(itemMenu.e.path);
            }
        }

        MenuItem {
            visible: !itemMenu.inTrash && (itemMenu.e?.isDir ?? false) && !itemMenu.many
            iconName: "terminal"
            text: I18n.tr("Open in Terminal")
            onClicked: {
                itemMenu.close();
                FilesApp.terminalHere(itemMenu.e.path);
            }
        }

        MenuItem {
            iconName: "link"
            text: itemMenu.many ? I18n.tr("Copy Paths") : I18n.tr("Copy Path")
            shortcut: "Ctrl + Shift + C"
            onClicked: {
                itemMenu.close();
                FilesApp.copyText(itemMenu.v.targets().join("\n"));
            }
        }

        Separator {}

        MenuItem {
            visible: !itemMenu.inTrash
            iconName: "delete"
            text: I18n.tr("Move to Trash")
            shortcut: "Delete"
            onClicked: {
                itemMenu.close();
                win.trashSelection(false);
            }
        }

        MenuItem {
            iconName: "delete_forever"
            danger: true
            text: I18n.tr("Delete for Good…")
            shortcut: itemMenu.inTrash ? "Delete" : "Shift + Delete"
            onClicked: {
                itemMenu.close();
                win.trashSelection(true);
            }
        }

        Separator {}

        MenuItem {
            iconName: "info"
            text: I18n.tr("Properties")
            shortcut: "Ctrl + I"
            onClicked: {
                itemMenu.close();
                win.showProperties();
            }
        }
    }

    FileMenu {
        id: backgroundMenu

        anchorItem: content
        width: 270

        readonly property var v: win.menuView
        readonly property bool plain: !(v?.virtualPlace ?? true) && !(v?.inTrash ?? false)

        MenuItem {
            visible: backgroundMenu.plain
            iconName: "create_new_folder"
            text: I18n.tr("New Folder…")
            shortcut: "Ctrl + Shift + N"
            onClicked: {
                backgroundMenu.close();
                win.newFolder();
            }
        }

        MenuItem {
            visible: backgroundMenu.plain
            iconName: "note_add"
            text: I18n.tr("New File…")
            onClicked: {
                backgroundMenu.close();
                win.newFile();
            }
        }

        MenuItem {
            visible: backgroundMenu.plain
            enabled: FilesApp.clipPaths.length > 0 || true
            iconName: "content_paste"
            text: I18n.tr("Paste")
            shortcut: "Ctrl + V"
            onClicked: {
                backgroundMenu.close();
                win.paste();
            }
        }

        MenuItem {
            iconName: "select_all"
            text: I18n.tr("Select All")
            shortcut: "Ctrl + A"
            onClicked: {
                backgroundMenu.close();
                win.selectAll();
            }
        }

        MenuItem {
            visible: backgroundMenu.v?.inTrash ?? false
            iconName: "delete_forever"
            danger: true
            text: I18n.tr("Empty Trash…")
            onClicked: {
                backgroundMenu.close();
                win.confirmEmptyTrash();
            }
        }

        Separator {}

        MenuItem {
            visible: backgroundMenu.plain
            iconName: "terminal"
            text: I18n.tr("Open in Terminal")
            shortcut: "F4"
            onClicked: {
                backgroundMenu.close();
                FilesApp.terminalHere(backgroundMenu.v.folder);
            }
        }

        MenuItem {
            visible: backgroundMenu.plain
            iconName: FilesApp.isBookmarked(backgroundMenu.v?.path ?? "") ? "bookmark_remove" : "bookmark_add"
            text: FilesApp.isBookmarked(backgroundMenu.v?.path ?? "") ? I18n.tr("Remove from Sidebar") : I18n.tr("Add to Sidebar")
            onClicked: {
                backgroundMenu.close();
                const p = backgroundMenu.v.path;
                if (FilesApp.isBookmarked(p))
                    FilesApp.removeBookmark(p);
                else
                    FilesApp.addBookmark(p);
            }
        }

        MenuItem {
            visible: backgroundMenu.plain
            iconName: "link"
            text: I18n.tr("Copy Path")
            onClicked: {
                backgroundMenu.close();
                FilesApp.copyText(backgroundMenu.v.path);
            }
        }

        MenuItem {
            iconName: win.showHidden ? "visibility_off" : "visibility"
            text: win.showHidden ? I18n.tr("Hide Hidden Files") : I18n.tr("Show Hidden Files")
            shortcut: "Ctrl + H"
            onClicked: {
                backgroundMenu.close();
                win.setShowHidden(!win.showHidden);
            }
        }

        Separator {
            visible: backgroundMenu.plain
        }

        MenuItem {
            visible: backgroundMenu.plain
            iconName: "info"
            text: I18n.tr("Folder Properties")
            onClicked: {
                backgroundMenu.close();
                FilesService.stat(backgroundMenu.v.path, r => {
                    if (r.entry)
                        properties.show([r.entry]);
                });
            }
        }
    }

    FileMenu {
        id: folderMenu

        anchorItem: content
        width: 250

        MenuItem {
            iconName: "tab"
            text: I18n.tr("Open in New Tab")
            onClicked: {
                folderMenu.close();
                win.newTab(win.menuFolder, true);
            }
        }

        MenuItem {
            iconName: "open_in_browser"
            text: I18n.tr("Open in New Window")
            onClicked: {
                folderMenu.close();
                FilesApp.newWindowRequested(win.menuFolder);
            }
        }

        MenuItem {
            iconName: "terminal"
            text: I18n.tr("Open in Terminal")
            onClicked: {
                folderMenu.close();
                FilesApp.terminalHere(win.menuFolder);
            }
        }

        MenuItem {
            iconName: "bookmark_add"
            visible: !FilesApp.isBookmarked(win.menuFolder)
            text: I18n.tr("Add to Sidebar")
            onClicked: {
                folderMenu.close();
                FilesApp.addBookmark(win.menuFolder);
            }
        }

        MenuItem {
            iconName: "link"
            text: I18n.tr("Copy Path")
            onClicked: {
                folderMenu.close();
                FilesApp.copyText(win.menuFolder);
            }
        }
    }

    FileMenu {
        id: bookmarkMenu

        property var bookmark: null

        anchorItem: content
        width: 230

        MenuItem {
            iconName: "tab"
            text: I18n.tr("Open in New Tab")
            onClicked: {
                bookmarkMenu.close();
                win.newTab(bookmarkMenu.bookmark.path, true);
            }
        }

        MenuItem {
            iconName: "edit"
            text: I18n.tr("Rename…")
            onClicked: {
                bookmarkMenu.close();
                const b = bookmarkMenu.bookmark;
                nameDialog.ask(I18n.tr("Rename Bookmark"), I18n.tr("Name"), b.name, I18n.tr("Rename"), false, name => FilesApp.renameBookmark(b.path, name));
            }
        }

        MenuItem {
            iconName: "bookmark_remove"
            text: I18n.tr("Remove from Sidebar")
            onClicked: {
                bookmarkMenu.close();
                FilesApp.removeBookmark(bookmarkMenu.bookmark.path);
            }
        }
    }

    FileMenu {
        id: deviceMenu

        property var device: null

        anchorItem: content
        width: 230

        MenuItem {
            visible: (deviceMenu.device?.mountpoint ?? "") === ""
            iconName: "folder_open"
            text: I18n.tr("Open")
            onClicked: {
                deviceMenu.close();
                FilesApp.mount(deviceMenu.device, where => win.go(where));
            }
        }

        MenuItem {
            visible: (deviceMenu.device?.mountpoint ?? "") !== ""
            iconName: "eject"
            text: I18n.tr("Unmount")
            onClicked: {
                deviceMenu.close();
                FilesApp.unmount(deviceMenu.device, false);
            }
        }

        MenuItem {
            visible: (deviceMenu.device?.mountpoint ?? "") !== "" && (deviceMenu.device?.removable ?? false)
            iconName: "usb_off"
            text: I18n.tr("Eject")
            onClicked: {
                deviceMenu.close();
                FilesApp.unmount(deviceMenu.device, true);
            }
        }
    }

    FileMenu {
        id: sortMenu

        anchorItem: content
        width: 230

        Repeater {
            model: [
                {
                    "key": "name",
                    "label": I18n.tr("Name"),
                    "icon": "sort_by_alpha"
                },
                {
                    "key": "mtime",
                    "label": I18n.tr("Modified"),
                    "icon": "schedule"
                },
                {
                    "key": "size",
                    "label": I18n.tr("Size"),
                    "icon": "straighten"
                },
                {
                    "key": "type",
                    "label": I18n.tr("Type"),
                    "icon": "category"
                }
            ]

            MenuItem {
                required property var modelData

                iconName: win.sortKey === modelData.key ? "check" : modelData.icon
                text: modelData.label
                onClicked: {
                    sortMenu.close();
                    win.setSort(modelData.key, win.sortDescending);
                }
            }
        }

        Separator {}

        MenuItem {
            iconName: win.sortDescending ? "arrow_downward" : "arrow_upward"
            text: win.sortDescending ? I18n.tr("Descending") : I18n.tr("Ascending")
            onClicked: {
                sortMenu.close();
                win.setSort(win.sortKey, !win.sortDescending);
            }
        }
    }

    FileMenu {
        id: mainMenu

        anchorItem: content
        width: 280

        MenuItem {
            iconName: "open_in_browser"
            text: I18n.tr("New Window")
            shortcut: "Ctrl + N"
            onClicked: {
                mainMenu.close();
                FilesApp.newWindowRequested(win.view ? win.view.folder : "");
            }
        }

        MenuItem {
            iconName: "tab"
            text: I18n.tr("New Tab")
            shortcut: "Ctrl + T"
            onClicked: {
                mainMenu.close();
                win.newTab("", true);
            }
        }

        MenuItem {
            iconName: "vertical_split"
            text: win.currentPage?.split ? I18n.tr("Close Split View") : I18n.tr("Split View")
            shortcut: "F3"
            onClicked: {
                mainMenu.close();
                win.toggleSplit();
            }
        }

        Separator {}

        MenuItem {
            iconName: "create_new_folder"
            text: I18n.tr("New Folder…")
            shortcut: "Ctrl + Shift + N"
            onClicked: {
                mainMenu.close();
                win.newFolder();
            }
        }

        MenuItem {
            iconName: "undo"
            enabled: FilesApp.undoStack.length > 0
            text: FilesApp.undoStack.length > 0 ? I18n.tr("Undo %1").arg(FilesApp.undoStack[FilesApp.undoStack.length - 1].label) : I18n.tr("Undo")
            shortcut: "Ctrl + Z"
            onClicked: {
                mainMenu.close();
                FilesApp.undo();
            }
        }

        Separator {}

        MenuItem {
            iconName: win.showHidden ? "visibility_off" : "visibility"
            text: win.showHidden ? I18n.tr("Hide Hidden Files") : I18n.tr("Show Hidden Files")
            shortcut: "Ctrl + H"
            onClicked: {
                mainMenu.close();
                win.setShowHidden(!win.showHidden);
            }
        }

        MenuItem {
            iconName: win.showPreview ? "right_panel_close" : "right_panel_open"
            text: win.showPreview ? I18n.tr("Hide Preview") : I18n.tr("Show Preview")
            shortcut: "Space"
            onClicked: {
                mainMenu.close();
                win.setShowPreview(!win.showPreview);
            }
        }

        MenuItem {
            iconName: "left_panel_open"
            text: win.showSidebar ? I18n.tr("Hide Sidebar") : I18n.tr("Show Sidebar")
            shortcut: "F9"
            onClicked: {
                mainMenu.close();
                win.setShowSidebar(!win.showSidebar);
            }
        }

        Separator {}

        MenuItem {
            iconName: "terminal"
            text: I18n.tr("Open in Terminal")
            shortcut: "F4"
            onClicked: {
                mainMenu.close();
                if (win.view && win.view.folder !== "")
                    FilesApp.terminalHere(win.view.folder);
            }
        }

        MenuItem {
            iconName: "keyboard"
            text: I18n.tr("Keyboard Shortcuts")
            shortcut: "Ctrl + ?"
            onClicked: {
                mainMenu.close();
                shortcuts.opened = true;
            }
        }
    }

    // -------------------------------------------------------------- dialogs
    FilesNameDialog {
        id: nameDialog

        anchors.fill: parent
        onFinished: win.focusView()
    }

    FilesConfirmDialog {
        id: confirm

        anchors.fill: parent
        onFinished: win.focusView()
    }

    FilesConflictDialog {
        anchors.fill: parent
        op: win.isActive || FilesApp.windowsOpen === 1 ? FilesApp.conflictOp : null
        onFinished: win.focusView()
    }

    FilesPropertiesDialog {
        id: properties

        anchors.fill: parent
        onOpenWithRequested: paths => openWith.show(paths)
        onFinished: win.focusView()
    }

    FilesOpenWithDialog {
        id: openWith

        anchors.fill: parent
        onFinished: win.focusView()
    }

    FilesShortcutsDialog {
        id: shortcuts

        anchors.fill: parent
        onRejected: {
            opened = false;
            win.focusView();
        }
    }
}
