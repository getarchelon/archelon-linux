pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import qs.Services
import qs.DCommon.Common as DC
import qs.DCommon.Widgets
import qs.DCommon.FileBrowser

// One folder on screen: the shell's file browser, with Files' menus, drag and drop, and a
// banner for the places that aren't a plain folder (Trash, Recent, a search).
FocusScope {
    id: root

    required property var win          // the FilesWindow
    property string startPath: ""
    property bool active: false        // the one the window's buttons and keys act on
    property bool split: false         // one of two side by side: show which is active

    readonly property alias browser: browser
    readonly property string path: browser.path
    readonly property bool inTrash: path === FilesApp.trashFiles
    readonly property bool inRecent: path === FilesApp.recentPath
    readonly property var search: FilesService.parseSearch(path)
    readonly property bool virtualPlace: FilesService.isVirtual(path)
    readonly property string title: {
        if (inTrash)
            return I18n.tr("Trash");
        if (inRecent)
            return I18n.tr("Recent");
        if (search)
            return I18n.tr("“%1” in %2").arg(search.text).arg(placeName(search.dir));
        return placeName(path);
    }
    readonly property var selectedPaths: browser.selection.paths
    readonly property int itemCount: browser.directory.count

    signal activated

    function placeName(p) {
        if (p === "/")
            return I18n.tr("File System");
        if (p === FilesApp.home)
            return I18n.tr("Home");
        return FilePaths.baseName(p);
    }

    // What an action applies to: the selection, else the item under the cursor.
    function targets() {
        const sel = browser.selection.paths.slice();
        if (sel.length > 0)
            return sel;
        const cur = browser.currentEntry;
        return cur ? [cur.path] : [];
    }

    function targetEntries() {
        const sel = browser.selectedEntries;
        if (sel.length > 0)
            return sel;
        const cur = browser.currentEntry;
        return cur ? [cur] : [];
    }

    // The folder new things go in and pastes land in (a search's: the folder searched).
    readonly property string folder: virtualPlace ? (search ? search.dir : "") : path

    function go(target) {
        if (!target)
            return;
        const start = FilePaths.normalize(target) || target;
        if (FilesService.isVirtual(start) || start === FilesApp.trashFiles) {
            browser.navigate(start);
            return;
        }
        FilesService.stat(start, result => {
            if (result.error) {
                win.notify(FileFormat.listingError(result.code));
                return;
            }
            if (result.entry?.isDir)
                browser.navigate(start);
            else
                browser.reveal(start);
        });
    }

    function openEntries(entries, inNewTabs) {
        const files = [];
        for (const e of entries) {
            if (e.isDir) {
                if (inNewTabs || entries.length > 1)
                    win.newTab(e.path, false);
                else
                    browser.navigate(e.path);
            } else {
                files.push(e.path);
            }
        }
        if (files.length > 0)
            FilesApp.open(files);
    }

    function openSelection() {
        openEntries(targetEntries(), false);
    }

    Component.onCompleted: go(startPath || FilesApp.home)

    // Searching from here: results in this view, Back returns to the folder.
    function runSearch(text) {
        const base = search ? search.dir : (virtualPlace || inTrash ? FilesApp.home : path);
        if (text.trim() === "") {
            if (search)
                browser.back();
            return;
        }
        const target = FilesService.searchPath(base, text.trim());
        if (search)
            browser.restoreState({
                "path": target,
                "back": browser.saveState().back,
                "forward": []
            });
        else
            browser.navigate(target);
    }

    Rectangle {
        id: banner

        readonly property bool shown: root.inTrash || root.inRecent || root.search !== null

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: shown ? 52 : 0
        visible: shown
        radius: DC.Style.cornerRadiusL
        color: DC.Style.floatingWindowNestedSurface

        DIcon {
            id: bannerIcon

            anchors.left: parent.left
            anchors.leftMargin: DC.Style.spacingL
            anchors.verticalCenter: parent.verticalCenter
            name: root.inTrash ? "delete" : root.inRecent ? "schedule" : "search"
            size: DC.Style.iconSizeMedium
            color: DC.Style.primary
        }

        Column {
            anchors.left: bannerIcon.right
            anchors.leftMargin: DC.Style.spacingM
            anchors.right: bannerActions.left
            anchors.rightMargin: DC.Style.spacingM
            anchors.verticalCenter: parent.verticalCenter

            StyledText {
                width: parent.width
                text: root.title
                font.pixelSize: DC.Style.fontSizeMedium
                font.weight: DC.Style.fontWeightMedium
                color: DC.Style.surfaceText
                elide: Text.ElideRight
            }

            StyledText {
                width: parent.width
                text: {
                    const n = browser.directory.total;
                    if (browser.directory.loading)
                        return root.search ? I18n.tr("Searching…") : I18n.tr("Loading…");
                    if (root.inTrash)
                        return n === 0 ? I18n.tr("Empty") : (n === 1 ? I18n.tr("1 item") : I18n.tr("%1 items").arg(n)) + I18n.tr(" · restore them, or empty the Trash to free the space");
                    if (root.search)
                        return (n === 1 ? I18n.tr("1 match") : I18n.tr("%1 matches").arg(n)) + I18n.tr(" in this folder and every folder inside");
                    return I18n.tr("Files you opened lately");
                }
                font.pixelSize: DC.Style.fontSizeSmall
                color: DC.Style.surfaceTextSecondary
                elide: Text.ElideRight
            }
        }

        Row {
            id: bannerActions

            anchors.right: parent.right
            anchors.rightMargin: DC.Style.spacingM
            anchors.verticalCenter: parent.verticalCenter
            spacing: DC.Style.spacingS

            DButton {
                visible: root.inTrash && root.selectedPaths.length > 0
                text: I18n.tr("Restore")
                iconName: "restore_from_trash"
                variant: "tonal"
                onClicked: FilesApp.restore(root.selectedPaths.map(p => FilePaths.baseName(p)))
            }

            DButton {
                visible: root.inTrash
                enabled: browser.directory.total > 0
                text: I18n.tr("Empty Trash")
                iconName: "delete_forever"
                variant: "tonal"
                danger: true
                onClicked: root.win.confirmEmptyTrash()
            }
        }
    }

    FileBrowserView {
        id: browser

        anchors.top: banner.bottom
        anchors.topMargin: banner.shown ? DC.Style.spacingS : 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        focus: true
        backend: FilesService
        showSidebar: false
        showNavigation: false
        showPathBar: !root.virtualPlace && !root.inTrash
        showHidden: root.win.showHidden
        sortKey: root.inRecent ? "used" : root.win.sortKey
        sortDescending: root.inRecent ? true : root.win.sortDescending
        viewMode: root.win.viewMode
        gridZoom: root.win.gridZoom
        listZoom: root.win.listZoom
        listColumns: root.inTrash ? ["origin", "deleted", "size"] : root.inRecent ? ["location", "used", "size"] : root.search ? ["location", "size", "modified"] : ["size", "modified", "type"]
        columnWidths: root.win.columnWidths
        multiSelect: true
        dragEnabled: !root.inTrash
        dropEnabled: !root.virtualPlace
        showSelectionFooter: false
        previewDrawer: true
        previewOpen: root.win.showPreview
        previewWidth: root.win.previewWidth
        previewKeys: true
        escapeClearsSelection: true
        cutSet: FilesApp.cutSet
        countFolders: true
        dirsFirst: !root.inRecent
        paneColor: DC.Style.floatingWindowNestedSurface
        chipColor: DC.Style.chipSurfaceNested
        paneBorderWidth: root.split && root.active ? 1 : 0
        paneBorderColor: DC.Style.withAlpha(DC.Style.primary, 0.5)
        emptyText: root.search ? I18n.tr("Nothing here matches") : root.inTrash ? I18n.tr("The Trash is empty") : root.inRecent ? I18n.tr("Nothing opened lately") : I18n.tr("This folder is empty")

        onActivateRequested: entry => root.openEntries([entry], false)
        onTabRequested: target => root.win.newTab(target, false)
        onFocusRequested: root.activated()
        onRenameRequested: (target, name) => FilesApp.rename(target, name)
        onSortRequested: key => root.win.setSort(key, key === root.win.sortKey ? !root.win.sortDescending : false)
        onZoomRequested: (forMode, level) => root.win.setZoom(forMode, level)
        onColumnResizeRequested: (id, width) => root.win.setColumnWidth(id, width)
        onPreviewToggleRequested: root.win.setShowPreview(!root.win.showPreview)
        onPreviewResized: width => root.win.previewWidth = width
        onItemsDropped: (dest, drop) => root.win.dropInto(dest, drop)
        onDragRequested: paths => dragProxy.begin(paths)
        onItemMenuRequested: (index, pointX, pointY, modifiers) => {
            root.activated();
            const entry = browser.body.entryAt(index);
            if (!entry)
                return;
            if (!browser.selection.contains(entry.path))
                browser.selection.select(entry.path);
            const p = browser.mapToItem(null, pointX, pointY);
            root.win.showItemMenu(root, entry, p.x, p.y);
        }
        onBackgroundMenuRequested: (pointX, pointY) => {
            root.activated();
            const p = browser.mapToItem(null, pointX, pointY);
            root.win.showBackgroundMenu(root, p.x, p.y);
        }
        onPathMenuRequested: (target, pointX, pointY) => {
            root.activated();
            const p = browser.mapToItem(null, pointX, pointY);
            root.win.showFolderMenu(root, target, p.x, p.y);
        }
        onNavigating: target => root.activated()
    }

    // Dragging files out: to another folder here, another window, or another app.
    Item {
        id: dragProxy

        property var paths: []

        function begin(list) {
            if (list.length === 0)
                return;
            paths = list;
            Drag.mimeData = {
                "text/uri-list": FilesApp.uriList(list)
            };
            Drag.active = true;
        }

        width: 1
        height: 1
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction | Qt.LinkAction
        Drag.proposedAction: Qt.MoveAction
        Drag.onDragFinished: dropAction => {
            Drag.active = false;
        }
    }
}
