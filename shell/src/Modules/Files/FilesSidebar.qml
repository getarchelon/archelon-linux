pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.Services
import qs.DCommon.Common as DC
import qs.DCommon.Widgets
import qs.DCommon.FileBrowser

// The places down the left: your folders, Recent, bookmarks (drop a folder here to add
// one), drives (opened when you pick one, with an eject button), the file system and the
// Trash. Dropping files on a place moves them there (on the Trash: trashes them).
DFlickable {
    id: root

    required property var win
    property string currentPath: ""

    signal placeSelected(string path)
    signal placeTabRequested(string path)
    signal bookmarkMenuRequested(var bookmark, real x, real y)
    signal deviceMenuRequested(var device, real x, real y)

    readonly property var userPlaces: {
        const dirs = FilesService.userDirs || [];
        const icons = {
            "home": "home",
            "DESKTOP": "desktop_windows",
            "DOCUMENTS": "description",
            "DOWNLOAD": "download",
            "MUSIC": "music_note",
            "PICTURES": "image",
            "VIDEOS": "movie"
        };
        return dirs.map(d => ({
                    "path": d.path,
                    "label": d.key === "home" ? I18n.tr("Home") : d.name,
                    "glyph": icons[d.key] || "folder"
                }));
    }

    clip: true
    contentHeight: column.implicitHeight + DC.Style.spacingM * 2

    function select(path) {
        placeSelected(path);
    }

    Column {
        id: column

        x: DC.Style.spacingS
        y: DC.Style.spacingS
        width: root.width - DC.Style.spacingS * 2
        spacing: DC.Style.spacingS

        FilePlaceSection {
            width: parent.width
            title: I18n.tr("Places")

            FilePlaceRow {
                label: I18n.tr("Recent")
                glyph: "schedule"
                path: FilesApp.recentPath
                selected: root.currentPath === FilesApp.recentPath
                onClicked: root.select(FilesApp.recentPath)
                onMiddleClicked: root.placeTabRequested(FilesApp.recentPath)
            }

            Repeater {
                model: root.userPlaces

                FilePlaceRow {
                    required property var modelData

                    label: modelData.label
                    glyph: modelData.glyph
                    path: modelData.path
                    dropPath: modelData.path
                    selected: root.currentPath === modelData.path
                    onClicked: root.select(modelData.path)
                    onMiddleClicked: root.placeTabRequested(modelData.path)
                    onDropped: drop => root.win.dropInto(modelData.path, drop)
                    onSpringLoaded: root.select(modelData.path)
                }
            }
        }

        FilePlaceSection {
            width: parent.width
            title: I18n.tr("Bookmarks")
            visible: FilesApp.bookmarks.length > 0 || bookmarkDrop.containsDrag

            Repeater {
                model: FilesApp.bookmarks

                FilePlaceRow {
                    id: bookmarkRow

                    required property var modelData
                    required property int index

                    label: modelData.name
                    glyph: "bookmark"
                    path: modelData.path
                    dropPath: modelData.path
                    tooltipText: modelData.path
                    selected: root.currentPath === modelData.path
                    actionIcon: "close"
                    actionTooltip: I18n.tr("Remove from the sidebar")
                    onActionTriggered: FilesApp.removeBookmark(modelData.path)
                    onClicked: root.select(modelData.path)
                    onMiddleClicked: root.placeTabRequested(modelData.path)
                    onDropped: drop => root.win.dropInto(modelData.path, drop)
                    onSpringLoaded: root.select(modelData.path)

                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: point => {
                            const p = bookmarkRow.mapToItem(null, point.position.x, point.position.y);
                            root.bookmarkMenuRequested(bookmarkRow.modelData, p.x, p.y);
                        }
                    }
                }
            }
        }

        FilePlaceSection {
            width: parent.width
            title: I18n.tr("Drives")
            visible: FilesApp.devices.length > 0

            Repeater {
                model: FilesApp.devices

                FilePlaceRow {
                    id: deviceRow

                    required property var modelData

                    label: modelData.label || FileFormat.size(modelData.size) + " " + I18n.tr("drive")
                    subtitle: modelData.mountpoint === "" ? FileFormat.size(modelData.size) : ""
                    glyph: modelData.removable ? "usb" : "hard_drive"
                    path: modelData.mountpoint
                    dropPath: modelData.mountpoint
                    tooltipText: modelData.device + (modelData.mountpoint ? " · " + modelData.mountpoint : "")
                    selected: modelData.mountpoint !== "" && root.currentPath === modelData.mountpoint
                    actionIcon: modelData.mountpoint !== "" ? "eject" : ""
                    actionTooltip: modelData.removable ? I18n.tr("Eject") : I18n.tr("Unmount")
                    onActionTriggered: FilesApp.unmount(modelData, modelData.removable)
                    onClicked: {
                        if (modelData.mountpoint !== "")
                            root.select(modelData.mountpoint);
                        else
                            FilesApp.mount(modelData, where => root.select(where));
                    }
                    onDropped: drop => {
                        if (modelData.mountpoint !== "")
                            root.win.dropInto(modelData.mountpoint, drop);
                    }

                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: point => {
                            const p = deviceRow.mapToItem(null, point.position.x, point.position.y);
                            root.deviceMenuRequested(deviceRow.modelData, p.x, p.y);
                        }
                    }
                }
            }
        }

        FilePlaceSection {
            width: parent.width
            title: I18n.tr("Other")

            FilePlaceRow {
                label: I18n.tr("File System")
                glyph: "dns"
                path: "/"
                selected: root.currentPath === "/"
                onClicked: root.select("/")
                onMiddleClicked: root.placeTabRequested("/")
            }

            FilePlaceRow {
                label: I18n.tr("Trash")
                glyph: FilesApp.trashFull ? "delete" : "delete_outline"
                path: FilesApp.trashFiles
                dropPath: FilesApp.trashFiles
                selected: root.currentPath === FilesApp.trashFiles
                onClicked: root.select(FilesApp.trashFiles)
                onMiddleClicked: root.placeTabRequested(FilesApp.trashFiles)
                onDropped: drop => {
                    const paths = root.win.dropPaths(drop);
                    if (paths.length > 0)
                        FilesApp.trash(paths);
                    drop.accept(Qt.MoveAction);
                }
            }
        }
    }

    // Drop a folder in the empty space below the places: it's bookmarked.
    DropArea {
        id: bookmarkDrop

        anchors.left: parent.left
        anchors.right: parent.right
        y: column.y + column.height
        height: Math.max(48, root.height - y)
        keys: ["text/uri-list"]
        onDropped: drop => {
            for (const p of root.win.dropPaths(drop))
                FilesApp.addBookmark(p);
            drop.accept(Qt.LinkAction);
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: DC.Style.spacingS
            radius: DC.Style.cornerRadiusM
            visible: bookmarkDrop.containsDrag
            color: DC.Style.withAlpha(DC.Style.primary, 0.08)
            border.width: 1
            border.color: DC.Style.withAlpha(DC.Style.primary, 0.4)

            StyledText {
                anchors.centerIn: parent
                text: I18n.tr("Drop a folder to bookmark it")
                color: DC.Style.primary
                font.pixelSize: DC.Style.fontSizeSmall
            }
        }
    }
}
