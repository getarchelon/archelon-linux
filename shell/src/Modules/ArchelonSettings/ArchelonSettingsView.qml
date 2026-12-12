// Archelon Settings: how it looks. Plain QtQuick (sections, cards, values and colours come
// in as properties; changes go out as signals) so it renders anywhere, the tests' preview
// included; ArchelonSettings.qml fills it and does what it asks.
//
// Keys: type to search (the search box always has the keys). ↑↓ move through the rows,
// ← → change a slider or a choice, Space or ↵ flips a switch / opens / runs, ⌃↑ ⌃↓ change
// section, ⌫ on an empty search goes back from a page, Esc goes back, then closes.
import QtQuick
import "settings.js" as S

FocusScope {
    id: view

    property color accent: "#0ea5e9"
    property color surface: "#141012"
    property color text: "#f0dede"
    property color muted: "#9c8b8d"
    property string font: "Inter"
    property string mono: "JetBrainsMono Nerd Font"
    property string iconFont: "Material Symbols Rounded"
    property real radius: 8
    property bool framed: true      // a rounded panel (the preview); false in a real window
    // A real window draws its own controls: it is the shell's, so it gets no titlebar from
    // the compositor. The title area moves it (a double-click maximises), and minimise
    // (where windows minimise to the Dock), maximise and close sit at the top right.
    property bool windowControls: false
    property bool canMinimize: false

    property var sections: []       // [{id, title, icon}] for the sidebar
    property string current: ""     // the section shown
    property var crumbs: []         // ["Sound"] or ["Sound", "Advanced"]
    property string blurb: ""
    // S.cards(): [{title, hint, rows: [{kind, index, row, key}]}]. Bind `cardsIn`; the page is
    // rebuilt only when its shape changes (a row shown or hidden, another page), so open
    // editors in custom rows survive value changes. Rows read values through `getter`.
    property var cardsIn: []
    property var cards: []
    property var getter: null
    function valueOf(key) { return getter ? getter(key) : undefined; }
    property string _shape: ""
    function takeCards() {
        const shape = current + "|" + crumbs.join("/") + "|"
                    + JSON.stringify(cardsIn.map(c => [c.title, c.rows.map(r => r.index)]));
        if (shape !== _shape) {
            _shape = shape;
            cards = cardsIn;
        }
    }
    onCardsInChanged: takeCards()
    property var results: []        // search results (S.search entries)
    property var controller: null   // handed to custom rows (Custom/<Name>.qml)
    property alias query: search.text

    signal pick(string section)
    signal openPage(string page)
    signal back()
    signal setValue(string key, var value, int index)
    signal act(int index)
    signal openResult(int i)
    signal searched(string text)
    signal close()
    signal startMove()
    signal toggleMaximize()
    signal minimize()

    // The keyboard's place: an index into `targets` (rows that do something) or results.
    property int focusIndex: 0
    property int armed: -1          // a confirm action pressed once
    property int openMenu: -1       // a choice row whose menu is open (schema index)
    readonly property bool searching: search.text.trim() !== ""
    readonly property var targets: {
        const out = [];
        for (const c of cards)
            for (const r of c.rows)
                if (r.kind !== "info" && r.kind !== "custom")
                    out.push(r);
        return out;
    }
    readonly property var focusedRow: !searching && focusIndex >= 0 && focusIndex < targets.length ? targets[focusIndex] : null

    onCardsChanged: { focusIndex = Math.min(focusIndex, Math.max(0, targets.length - 1)); }
    onCurrentChanged: { focusIndex = 0; armed = -1; openMenu = -1; scroller.contentY = 0; }
    onCrumbsChanged: { focusIndex = 0; armed = -1; openMenu = -1; scroller.contentY = 0; }
    onResultsChanged: focusIndex = 0

    function focusInput() { search.forceActiveFocus(); }

    // Put the keyboard on a row by its schema index (a search result was opened).
    function focusSchemaRow(index) {
        for (let i = 0; i < targets.length; i++)
            if (targets[i].index === index) {
                focusIndex = i;
                Qt.callLater(ensureVisible);
                return;
            }
    }

    function sectionIndex() {
        for (let i = 0; i < sections.length; i++)
            if (sections[i].id === current)
                return i;
        return 0;
    }

    function activateRow(r) {
        if (!r)
            return;
        switch (r.kind) {
        case "toggle":
            view.setValue(r.key, !view.valueOf(r.key), r.index);
            break;
        case "choice":
            if ((r.row.options || []).length > 4)
                view.openMenu = view.openMenu === r.index ? -1 : r.index;
            else
                view.setValue(r.key, S.stepChoice(r.row, view.valueOf(r.key), 1) === view.valueOf(r.key) ? r.row.options[0][0] : S.stepChoice(r.row, view.valueOf(r.key), 1), r.index);
            break;
        case "page":
            view.openPage(r.row.page);
            break;
        case "slider":                      // Space on an "automatic" slider: switch it
            if (r.row.offValue !== undefined)
                view.setValue(r.key, S.sliderOff(r.row, view.valueOf(r.key)) ? S.sliderOnValue(r.row) : r.row.offValue, r.index);
            break;
        case "action":
            if (r.row.confirm && view.armed !== r.index) {
                view.armed = r.index;
                return;
            }
            view.armed = -1;
            view.act(r.index);
            break;
        case "text":
        case "color":
            editRequested(r.index);
            break;
        }
    }
    signal editRequested(int index)

    function adjust(r, delta) {
        if (!r)
            return false;
        if (r.kind === "slider") {
            view.setValue(r.key, S.sliderStep(r.row, view.valueOf(r.key), delta), r.index);
            return true;
        }
        if (r.kind === "choice") {
            view.setValue(r.key, S.stepChoice(r.row, view.valueOf(r.key), delta), r.index);
            return true;
        }
        if (r.kind === "toggle") {
            if ((delta > 0) !== !!view.valueOf(r.key))
                view.setValue(r.key, delta > 0, r.index);
            return true;
        }
        return false;
    }

    function moveFocus(delta) {
        const n = searching ? results.length : targets.length;
        if (!n)
            return;
        focusIndex = Math.max(0, Math.min(n - 1, focusIndex + delta));
        armed = -1;
        openMenu = -1;
        ensureVisible();
    }

    function ensureVisible() {
        const item = searching ? resultsRepeater.itemAt(focusIndex) : rowItem(focusIndex);
        if (!item)
            return;
        const p = item.mapToItem(scroller.contentItem, 0, 0);
        if (p.y < scroller.contentY + 8)
            scroller.contentY = Math.max(0, p.y - 60);
        else if (p.y + item.height > scroller.contentY + scroller.height - 8)
            scroller.contentY = Math.min(scroller.contentHeight - scroller.height, p.y + item.height - scroller.height + 24);
    }

    // The drawn row for a target index.
    property var rowItems: ({})
    function rowItem(i) {
        const r = targets[i];
        return r ? rowItems[r.index] : null;
    }

    implicitWidth: 980
    implicitHeight: 680

    Rectangle {
        id: panel
        anchors.fill: parent
        radius: view.framed ? view.radius + 6 : 0
        color: view.surface
        border.color: view.framed ? Qt.rgba(view.text.r, view.text.g, view.text.b, 0.08) : "transparent"
        clip: true

        // ---- the sidebar ------------------------------------------------------------
        Rectangle {
            id: sidebar
            width: 248
            height: parent.height
            color: Qt.rgba(view.text.r, view.text.g, view.text.b, 0.03)
            radius: panel.radius

            // The search box.
            Rectangle {
                id: searchBox
                x: 14; y: 16
                width: parent.width - 28
                height: 40
                radius: view.radius + 2
                color: Qt.rgba(view.text.r, view.text.g, view.text.b, 0.06)
                border.color: search.activeFocus && view.searching ? Qt.rgba(view.accent.r, view.accent.g, view.accent.b, 0.7) : "transparent"
                Text {
                    id: lens
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: "search"
                    font.family: view.iconFont
                    font.pixelSize: 20
                    color: view.searching ? view.accent : view.muted
                }
                TextInput {
                    id: search
                    anchors.left: lens.right
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: view.font
                    font.pixelSize: 14
                    color: view.text
                    selectionColor: Qt.rgba(view.accent.r, view.accent.g, view.accent.b, 0.4)
                    clip: true
                    focus: true
                    onTextChanged: view.searched(text)
                    Text {
                        visible: !search.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Search settings"
                        font: search.font
                        color: view.muted
                    }
                    Keys.onPressed: event => {
                        const ctrl = event.modifiers & Qt.ControlModifier;
                        const r = view.focusedRow;
                        if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                            const d = event.key === Qt.Key_Down ? 1 : -1;
                            if (ctrl && !view.searching) {
                                const i = Math.max(0, Math.min(view.sections.length - 1, view.sectionIndex() + d));
                                view.pick(view.sections[i].id);
                            } else if (view.openMenu >= 0 && r && r.kind === "choice") {
                                view.adjust(r, d);
                            } else {
                                view.moveFocus(d);
                            }
                            event.accepted = true;
                        } else if ((event.key === Qt.Key_Left || event.key === Qt.Key_Right) && !view.searching) {
                            event.accepted = view.adjust(r, event.key === Qt.Key_Right ? 1 : -1);
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            if (view.searching) {
                                if (view.results.length)
                                    view.openResult(view.focusIndex);
                            } else if (view.openMenu >= 0) {
                                view.openMenu = -1;
                            } else {
                                view.activateRow(r);
                            }
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Space && !view.searching && r) {
                            view.activateRow(r);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Backspace && !search.text && view.crumbs.length > 1) {
                            view.back();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Escape) {
                            if (view.openMenu >= 0)
                                view.openMenu = -1;
                            else if (search.text)
                                search.text = "";
                            else if (view.crumbs.length > 1)
                                view.back();
                            else
                                view.close();
                            event.accepted = true;
                        }
                    }
                }
            }

            // The sections.
            ListView {
                id: sectionList
                anchors.top: searchBox.bottom
                anchors.topMargin: 12
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 12
                width: parent.width
                model: view.sections
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                delegate: Item {
                    id: sec
                    required property var modelData
                    required property int index
                    readonly property bool on: modelData.id === view.current && !view.searching
                    width: sectionList.width
                    height: 38
                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        radius: view.radius
                        color: sec.on ? Qt.rgba(view.accent.r, view.accent.g, view.accent.b, 0.16)
                             : secMouse.containsMouse ? Qt.rgba(view.text.r, view.text.g, view.text.b, 0.05) : "transparent"
                        Text {
                            id: secIcon
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: sec.modelData.icon || "settings"
                            font.family: view.iconFont
                            font.pixelSize: 20
                            color: sec.on ? view.accent : view.muted
                        }
                        Text {
                            anchors.left: secIcon.right
                            anchors.leftMargin: 12
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: sec.modelData.title
                            font.family: view.font
                            font.pixelSize: 14
                            font.weight: sec.on ? Font.DemiBold : Font.Normal
                            color: view.text
                            elide: Text.ElideRight
                        }
                        MouseArea {
                            id: secMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: { search.text = ""; view.pick(sec.modelData.id); view.focusInput(); }
                        }
                    }
                }
            }
        }

        // ---- the page -----------------------------------------------------------------
        Item {
            id: page
            anchors.left: sidebar.right
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom

            // Title, with the way back from a sub-page.
            Item {
                id: titleBar
                width: parent.width
                height: view.blurb && !view.searching ? 92 : 72
                // Behind the crumbs (a crumb that goes back takes its own clicks).
                MouseArea {
                    anchors.fill: parent
                    enabled: view.windowControls
                    acceptedButtons: Qt.LeftButton
                    onPressed: view.startMove()
                    onDoubleClicked: view.toggleMaximize()
                }
                // Minimise, maximise, close: quiet icons, a soft round highlight under the
                // one you point at, close turning red (as on Archelon's titlebars).
                Row {
                    visible: view.windowControls
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    y: 14
                    spacing: 2
                    z: 1
                    Repeater {
                        model: [
                            { icon: "minimize", act: "minimize", shown: view.canMinimize },
                            { icon: "crop_square", act: "maximize", shown: true },
                            { icon: "close", act: "close", shown: true }
                        ]
                        Rectangle {
                            id: wbtn
                            required property var modelData
                            readonly property bool danger: modelData.act === "close"
                            visible: modelData.shown
                            width: 30; height: 30
                            radius: 15
                            color: !wbMouse.containsMouse ? "transparent"
                                 : danger ? "#e5484d" : Qt.rgba(view.text.r, view.text.g, view.text.b, 0.14)
                            Text {
                                anchors.centerIn: parent
                                text: wbtn.modelData.icon
                                font.family: view.iconFont
                                font.pixelSize: 18
                                color: wbMouse.containsMouse && wbtn.danger ? "white" : view.muted
                            }
                            MouseArea {
                                id: wbMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    if (wbtn.modelData.act === "minimize") view.minimize();
                                    else if (wbtn.modelData.act === "maximize") view.toggleMaximize();
                                    else view.close();
                                }
                            }
                        }
                    }
                }
                Row {
                    x: 36; y: 24
                    spacing: 8
                    Repeater {
                        model: view.searching ? ["Search"] : view.crumbs
                        Row {
                            id: crumb
                            required property string modelData
                            required property int index
                            readonly property bool last: index === (view.searching ? 0 : view.crumbs.length - 1)
                            spacing: 8
                            Text {
                                text: crumb.modelData
                                font.family: view.font
                                font.pixelSize: 24
                                font.weight: crumb.last ? Font.DemiBold : Font.Normal
                                color: crumb.last ? view.text : view.muted
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: !crumb.last
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: view.back()
                                }
                            }
                            Text {
                                visible: !crumb.last
                                anchors.verticalCenter: parent.verticalCenter
                                text: "chevron_right"
                                font.family: view.iconFont
                                font.pixelSize: 22
                                color: view.muted
                            }
                        }
                    }
                }
                Text {
                    visible: !!view.blurb && !view.searching
                    x: 36; y: 60
                    width: parent.width - 72
                    text: view.blurb
                    font.family: view.font
                    font.pixelSize: 13
                    color: view.muted
                    elide: Text.ElideRight
                }
            }

            Flickable {
                id: scroller
                anchors.top: titleBar.bottom
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                contentHeight: content.height + 40
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: content
                    x: 28
                    width: scroller.width - 56
                    spacing: 22

                    // Search results.
                    Column {
                        visible: view.searching
                        width: parent.width
                        spacing: 2
                        Text {
                            visible: view.searching && !view.results.length
                            text: "Nothing matches “" + search.text.trim() + "”"
                            font.family: view.font
                            font.pixelSize: 14
                            color: view.muted
                            topPadding: 8
                        }
                        Repeater {
                            id: resultsRepeater
                            model: view.searching ? view.results : []
                            Rectangle {
                                id: res
                                required property var modelData
                                required property int index
                                readonly property bool on: index === view.focusIndex
                                width: parent.width
                                height: 54
                                radius: view.radius
                                color: on ? Qt.rgba(view.accent.r, view.accent.g, view.accent.b, 0.16)
                                     : resMouse.containsMouse ? Qt.rgba(view.text.r, view.text.g, view.text.b, 0.05) : "transparent"
                                Text {
                                    id: resIcon
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: res.modelData.icon
                                    font.family: view.iconFont
                                    font.pixelSize: 22
                                    color: res.on ? view.accent : view.muted
                                }
                                Column {
                                    anchors.left: resIcon.right
                                    anchors.leftMargin: 14
                                    anchors.right: parent.right
                                    anchors.rightMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Text {
                                        width: parent.width
                                        text: res.modelData.label
                                        font.family: view.font
                                        font.pixelSize: 15
                                        color: view.text
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        width: parent.width
                                        text: res.modelData.kind === "section" ? (res.modelData.hint || "")
                                              : [res.modelData.sectionTitle, res.modelData.pageTitle, res.modelData.group].filter(x => x).join("  ›  ")
                                        font.family: view.font
                                        font.pixelSize: 12
                                        color: view.muted
                                        elide: Text.ElideRight
                                    }
                                }
                                MouseArea {
                                    id: resMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: view.openResult(res.index)
                                }
                            }
                        }
                    }

                    // The cards.
                    Repeater {
                        model: view.searching ? [] : view.cards
                        Column {
                            id: card
                            required property var modelData
                            width: content.width
                            spacing: 8
                            Text {
                                visible: !!card.modelData.title
                                leftPadding: 4
                                text: card.modelData.title
                                font.family: view.font
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: view.muted
                            }
                            Rectangle {
                                width: parent.width
                                height: rowsCol.height
                                radius: view.radius + 2
                                color: Qt.rgba(view.text.r, view.text.g, view.text.b, 0.045)
                                border.color: Qt.rgba(view.text.r, view.text.g, view.text.b, 0.06)
                                Column {
                                    id: rowsCol
                                    width: parent.width
                                    Repeater {
                                        model: card.modelData.rows
                                        SettingsRow {
                                            required property var modelData
                                            required property int index
                                            width: rowsCol.width
                                            item: modelData
                                            first: index === 0
                                            ui: view
                                        }
                                    }
                                }
                            }
                            Text {
                                visible: !!card.modelData.hint
                                width: parent.width
                                leftPadding: 4
                                text: card.modelData.hint
                                wrapMode: Text.WordWrap
                                font.family: view.font
                                font.pixelSize: 12
                                color: view.muted
                            }
                        }
                    }
                }
            }
        }
    }
}
