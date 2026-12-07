pragma Singleton
pragma ComponentBehavior: Bound

// DMS's login-screen sync (dms-greeter) isn't used on Archelon: the login screen is
// Archelon's own (greeter.qml, started by archelon-greeter), and your look reaches it
// through Modules/ArchelonLock/GreeterLook.qml. This keeps the names the lock-screen and
// user settings ask about, always "not available", so DMS's login-screen extras stay hidden.

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property bool available: false
    readonly property bool binaryExists: false
    readonly property bool configured: false
    readonly property bool enabled: false
    readonly property string slotState: ""
    readonly property bool syncing: false
    readonly property string syncStatus: ""
    readonly property bool linked: false

    signal syncFinished

    function refresh() {
    }

    function ensureDetected() {
    }

    function sync() {
    }

    function link() {
    }

    function unlink() {
    }
}
