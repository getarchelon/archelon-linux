import QtQuick
import qs.Common
import qs.DCommon.Common as DC
import qs.DCommon.Widgets
import qs.DCommon.FileBrowser

// Asks for a name: a new folder or file, an archive, a bookmark. With a file's name the
// part before the extension is selected, so typing keeps the extension.
DDialog {
    id: root

    property string label: ""
    property string acceptText: ""
    property var _callback: null

    signal finished

    function ask(title, label, initial, acceptText, selectStem, callback) {
        root.title = title;
        root.label = label;
        root.acceptText = acceptText;
        _callback = callback;
        field.text = initial;
        opened = true;
        Qt.callLater(() => {
            field.forceActiveFocus();
            const dot = initial.lastIndexOf(".");
            if (selectStem && dot > 0)
                field.select(0, initial.endsWith(".tar.gz") || initial.endsWith(".tar.xz") ? initial.length - 7 : dot);
            else
                field.selectAll();
        });
    }

    function _done(ok) {
        if (ok && !acceptEnabled)
            return;
        opened = false;
        const cb = _callback;
        _callback = null;
        if (ok && cb)
            cb(field.text.trim());
        finished();
    }

    embedded: false
    opened: false
    maximumWidth: 420
    acceptEnabled: FileFormat.validName(field.text.trim())
    onAccepted: _done(true)
    onRejected: _done(false)

    DTextField {
        id: field

        width: parent.width
        outlined: true
        labelText: root.label
        onAccepted: root._done(true)
    }

    actions: [
        DButton {
            text: I18n.tr("Cancel")
            variant: "text"
            onClicked: root._done(false)
        },
        DButton {
            enabled: root.acceptEnabled
            text: root.acceptText
            onClicked: root._done(true)
        }
    ]
}
