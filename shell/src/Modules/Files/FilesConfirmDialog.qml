import QtQuick
import qs.Common
import qs.DCommon.Widgets

// "Are you sure?" for what can't be undone: deleting for good, emptying the Trash.
DDialog {
    id: root

    property string acceptText: ""
    property var _callback: null

    signal finished

    function ask(title, text, acceptText, callback) {
        root.title = title;
        supportingText = text;
        root.acceptText = acceptText;
        _callback = callback;
        opened = true;
        Qt.callLater(() => cancelButton.forceActiveFocus());
    }

    function _done(ok) {
        opened = false;
        const cb = _callback;
        _callback = null;
        if (ok && cb)
            cb();
        finished();
    }

    embedded: false
    opened: false
    maximumWidth: 420
    onAccepted: _done(true)
    onRejected: _done(false)

    actions: [
        DButton {
            id: cancelButton

            text: I18n.tr("Cancel")
            variant: "text"
            onClicked: root._done(false)
        },
        DButton {
            text: root.acceptText
            variant: "tonal"
            danger: true
            onClicked: root._done(true)
        }
    ]
}
