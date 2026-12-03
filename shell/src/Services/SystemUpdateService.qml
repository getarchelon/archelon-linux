pragma Singleton
pragma ComponentBehavior: Bound

// Package updates for the bar's update widget and the Updates popout: `checkupdates`
// (pacman-contrib: checks against a fresh copy of the sync databases, no root, no partial
// upgrade), else `pacman -Qu` against the databases as they are. Checks run while something
// holds a Ref (or update notifications are on): soon after start, then every
// updaterIntervalSeconds. Installing is Archelon's own `archelon-update` in a terminal
// (it upgrades the system and applies Archelon's fixes); Archelon's release status is
// `archelon-update --status`, read by the popout and Settings themselves.

import QtQuick
import Quickshell
import qs.Common
import qs.Services

Singleton {
    id: root
    readonly property var log: Log.scoped("SystemUpdateService")

    property int refCount: 0
    property int releasesRefCount: 0
    readonly property bool pollWanted: refCount > 0 || SettingsData.updaterNotify

    function addRef(modules) {
        refCount++;
        if ((modules || []).includes("releases"))
            releasesRefCount++;
    }

    function removeRef(modules) {
        refCount = Math.max(0, refCount - 1);
        if ((modules || []).includes("releases"))
            releasesRefCount = Math.max(0, releasesRefCount - 1);
    }

    // pacman is always there on Archelon; false only until the first check says otherwise.
    property bool sysupdateAvailable: true
    property var availableUpdates: []
    property var _rawUpdates: []
    property bool isChecking: false
    property bool isUpgrading: false
    property bool hasError: false
    property string errorMessage: ""
    property string errorHint: ""
    property string errorCode: ""
    property var backends: sysupdateAvailable ? [{
            "id": "pacman",
            "repo": "system"
        }] : []
    property string pkgManager: "pacman"
    property string distribution: "archelon"
    property string distributionPretty: "Archelon"
    readonly property bool distributionSupported: sysupdateAvailable
    property int intervalSeconds: SettingsData.updaterIntervalSeconds || 86400
    property int lastCheckUnix: 0
    readonly property int nextCheckUnix: lastCheckUnix > 0 ? lastCheckUnix + intervalSeconds : 0
    property var releases: null

    readonly property int updateCount: availableUpdates.length
    readonly property var systemUpdates: availableUpdates
    readonly property bool shellUpdateAvailable: false
    readonly property bool helperAvailable: sysupdateAvailable
    readonly property bool systemHoldsAllowed: false
    readonly property bool pausedOnBattery: SettingsData.updaterPauseOnBattery && BatteryService.batteryAvailable && !BatteryService.isPluggedIn

    function canIgnorePackage(pkg) {
        // Arch repository packages must upgrade together.
        return false;
    }

    function isValidIgnoredName(name) {
        return /^[A-Za-z0-9@._+:\/-]+$/.test(name);
    }

    function ignorePackage(name) {
        return false;
    }

    function unignorePackage(name) {
        if (!name)
            return;
        SettingsData.set("updaterIgnoredPackages", (SettingsData.updaterIgnoredPackages || []).filter(p => p !== name));
    }

    // "name old -> new" lines (checkupdates, pacman -Qu)
    function parseUpdates(text) {
        const out = [];
        for (const line of String(text || "").split("\n")) {
            const m = /^(\S+)\s+(\S+)\s+->\s+(\S+)/.exec(line.trim());
            if (m)
                out.push({
                    "name": m[1],
                    "fromVersion": m[2],
                    "toVersion": m[3],
                    "repo": "system"
                });
        }
        return out;
    }

    function checkForUpdates() {
        if (isChecking)
            return;
        isChecking = true;
        // checkupdates: 0 updates listed, 2 none, 1 failed. pacman -Qu: 1 when there are none.
        const script = 'if command -v checkupdates >/dev/null 2>&1; then checkupdates; rc=$?; [ $rc -eq 2 ] && rc=0; exit $rc; ' + 'elif command -v pacman >/dev/null 2>&1; then pacman -Qu; exit 0; else exit 127; fi';
        Proc.runCommand("system-update-check", ["sh", "-c", script], (output, exitCode) => {
            isChecking = false;
            lastCheckUnix = Math.floor(Date.now() / 1000);
            if (exitCode === 127) {
                sysupdateAvailable = false;
                hasError = false;
                availableUpdates = [];
                return;
            }
            if (exitCode !== 0) {
                hasError = true;
                errorMessage = exitCode === 124 ? I18n.tr("The update check timed out") : I18n.tr("The update check failed (is the network up?)");
                return;
            }
            hasError = false;
            errorMessage = "";
            _rawUpdates = parseUpdates(output);
            availableUpdates = _rawUpdates;
            _maybeNotify();
        }, 0, 120000);
    }

    function loadReleases(force) {
    }

    function restartShell() {
        Quickshell.execDetached(["archelon-shell", "restart"]);   // not reload(): see shell.qml
    }

    function runUpdates(opts) {
        const custom = SettingsData.updaterUseCustomCommand ? (SettingsData.updaterCustomCommand || "").trim() : "";
        const command = custom ? ["sh", "-c", custom] : ["archelon-update"];
        Quickshell.execDetached(["archelon-terminal", "--title=Update", "--hold", "--"].concat(command));
    }

    function cancelUpdates() {
    }

    function setInterval(seconds) {
        intervalSeconds = seconds > 0 ? seconds : 86400;
    }

    // Only when the count grows past the last announcement.
    function _maybeNotify() {
        if (!SettingsData.updaterNotify)
            return;
        if (updateCount === 0) {
            if (SessionData.updaterNotifiedCount !== 0)
                SessionData.set("updaterNotifiedCount", 0);
            return;
        }
        if (updateCount <= SessionData.updaterNotifiedCount)
            return;
        const now = Math.floor(Date.now() / 1000);
        if (now - SessionData.updaterNotifiedUnix < SettingsData.updaterNotifyMinSeconds)
            return;
        const count = updateCount;
        SessionData.set("updaterNotifiedUnix", now);
        SessionData.set("updaterNotifiedCount", count);
        const summary = count === 1 ? I18n.tr("%1 update", "singular, %1 is 1, available system update count").arg(count) : I18n.tr("%1 updates", "plural, %1 is a count of available system updates").arg(count);
        // notify-send waits for the click and prints the action's name.
        Proc.runCommand("system-update-notify", ["notify-send", "-a", "Updates", "-i", "system-software-update", "--action=updater=" + I18n.tr("Settings"), summary, I18n.tr("Software updates are ready to install.", "notification body when system updates are available")], (output, exitCode) => {
            if (output.trim() === "updater")
                PopoutService.openSettingsWithTab("updater");
        }, 0, Proc.noTimeout);
    }

    Timer {
        id: startupCheck
        interval: 30000
        running: root.pollWanted && !root.pausedOnBattery && root.lastCheckUnix === 0
        onTriggered: root.checkForUpdates()
    }

    Timer {
        interval: 60000
        repeat: true
        running: root.pollWanted && !root.pausedOnBattery && root.lastCheckUnix > 0
        onTriggered: {
            if (Math.floor(Date.now() / 1000) >= root.nextCheckUnix)
                root.checkForUpdates();
        }
    }

    Component.onCompleted: {
        if (SettingsData.updaterCheckOnStart)
            Qt.callLater(checkForUpdates);
    }
}
