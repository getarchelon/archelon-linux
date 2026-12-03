pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.DCommon.Common as DC
import qs.DCommon.Widgets
import qs.DCommon.FileBrowser

// Pick the app to open something with: the ones made for its type first, every other app
// below. "Always use" makes the choice the default for that type of file.
DDialog {
    id: root

    property var paths: []
    property var result: null
    property string chosen: ""
    property bool makeDefault: false
    property bool showOthers: false
    property string filter: ""

    readonly property var shown: {
        const r = result;
        if (!r)
            return [];
        const f = filter.trim().toLowerCase();
        const list = (r.apps || []).concat(showOthers || f !== "" ? (r.others || []) : []);
        return f === "" ? list : list.filter(a => a.name.toLowerCase().includes(f));
    }

    signal finished

    function show(list) {
        paths = list;
        result = null;
        chosen = "";
        makeDefault = false;
        showOthers = false;
        filter = "";
        search.text = "";
        opened = true;
        FilesApp.query("apps", [list[0]], r => {
            root.result = r;
            const d = (r?.apps || []).find(a => a.default) || (r?.apps || [])[0];
            root.chosen = d ? d.id : "";
            if (!r || (r.apps || []).length === 0)
                root.showOthers = true;
        });
        Qt.callLater(() => search.forceActiveFocus());
    }

    function done(ok) {
        opened = false;
        if (ok && chosen !== "") {
            FilesApp.openWith(chosen, paths);
            if (makeDefault)
                FilesApp.query("set-default", [chosen, paths[0]], r => {
                    if (r && (r.errors || []).length === 0)
                        FilesApp.toast(I18n.tr("Files like this now open with %1").arg((root.result?.apps || []).concat(root.result?.others || []).find(a => a.id === root.chosen)?.name ?? root.chosen));
                });
        }
        finished();
    }

    embedded: false
    opened: false
    maximumWidth: 460
    title: I18n.tr("Open “%1” With").arg(paths.length > 0 ? FilePaths.baseName(paths[0]) : "")
    acceptEnabled: chosen !== ""
    onAccepted: done(true)
    onRejected: done(false)

    DSearchField {
        id: search

        width: parent.width
        placeholderText: I18n.tr("Find an app")
        onTextChanged: root.filter = text
        Keys.onDownPressed: event => {
            event.accepted = true;
            list.forceActiveFocus();
            list.currentIndex = Math.max(0, list.currentIndex);
        }
    }

    Rectangle {
        width: parent.width
        height: Math.min(320, Math.max(64, list.contentHeight + 8))
        radius: DC.Style.cornerRadiusL
        color: DC.Style.floatingWindowNestedSurface
        clip: true

        StyledText {
            anchors.centerIn: parent
            visible: root.result !== null && root.shown.length === 0
            text: I18n.tr("No apps found")
            color: DC.Style.surfaceTextSecondary
        }

        DLoadingIndicator {
            anchors.centerIn: parent
            visible: root.result === null && root.opened
        }

        ListView {
            id: list

            anchors.fill: parent
            anchors.margins: 4
            model: root.shown
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: true
            onCurrentIndexChanged: {
                if (currentIndex >= 0 && currentIndex < root.shown.length)
                    root.chosen = root.shown[currentIndex].id;
            }
            Keys.onReturnPressed: root.done(true)

            delegate: Rectangle {
                id: row

                required property var modelData
                required property int index
                readonly property bool picked: modelData.id === root.chosen

                width: ListView.view.width
                height: 44
                radius: DC.Style.cornerRadiusM
                color: picked ? DC.Style.withAlpha(DC.Style.primary, 0.14) : rowHover.hovered ? DC.Style.withAlpha(DC.Style.surfaceText, 0.05) : "transparent"

                HoverHandler {
                    id: rowHover
                }

                TapHandler {
                    onTapped: root.chosen = row.modelData.id
                    onDoubleTapped: {
                        root.chosen = row.modelData.id;
                        root.done(true);
                    }
                }

                AppIconRenderer {
                    id: appIcon

                    anchors.left: parent.left
                    anchors.leftMargin: DC.Style.spacingM
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28
                    height: 28
                    iconValue: row.modelData.icon || "application-x-executable"
                    iconSize: 28
                    fallbackText: row.modelData.name.charAt(0)
                }

                StyledText {
                    anchors.left: appIcon.right
                    anchors.leftMargin: DC.Style.spacingM
                    anchors.right: defaultTag.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.name
                    font.pixelSize: DC.Style.fontSizeMedium
                    font.weight: row.picked ? DC.Style.fontWeightMedium : Font.Normal
                    color: DC.Style.surfaceText
                    elide: Text.ElideRight
                }

                StyledText {
                    id: defaultTag

                    anchors.right: parent.right
                    anchors.rightMargin: DC.Style.spacingM
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.default ? I18n.tr("Default") : ""
                    font.pixelSize: DC.Style.fontSizeSmall
                    color: DC.Style.primary
                }
            }
        }
    }

    DButton {
        visible: !root.showOthers && (root.result?.others || []).length > 0 && root.filter === ""
        text: I18n.tr("Show all apps")
        variant: "text"
        onClicked: root.showOthers = true
    }

    DToggle {
        width: parent.width
        text: I18n.tr("Always use for this type of file")
        description: root.result ? root.result.mime : ""
        checked: root.makeDefault
        onToggled: checked => root.makeDefault = checked
    }

    actions: [
        DButton {
            text: I18n.tr("Cancel")
            variant: "text"
            onClicked: root.done(false)
        },
        DButton {
            enabled: root.chosen !== ""
            text: I18n.tr("Open")
            onClicked: root.done(true)
        }
    ]
}
