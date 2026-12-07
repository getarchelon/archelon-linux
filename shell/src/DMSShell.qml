pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Modals
import qs.Modals.Common
import qs.Modules
import qs.Modules.ArchelonControlCenter
import qs.Modules.ArchelonDialogs
import qs.Modules.ArchelonDock
import qs.Modules.ArchelonPopouts
import qs.Modules.ArchelonLock
import qs.Modules.Beacon
import qs.Modules.ArchelonSettings
import qs.Modules.Notepad
import qs.Widgets
import qs.Modules.ArchelonNotifications
import qs.Modules.ColorPicker
import qs.Modules.WorkspaceOverlays
import qs.Modules.DisplayConfig
import qs.Services

Item {
    id: root
    readonly property var log: Log.scoped("DMSShell")
    readonly property var _nightModeServiceRef: NightModeService
    readonly property var _brightnessServiceRef: BrightnessService
    readonly property var _refreshRateServiceRef: RefreshRateService
    // Archelon plugins: archelon-plugin serve, their widgets, search results and events.
    readonly property var _pluginHostRef: ArchelonPluginHost

    property var core: null

    property bool osdSurfacesLoaded: false
    property int pendingOsdResumeReloads: 0
    readonly property var notificationPopupScreens: SettingsData.notificationFocusedMonitor ? ShellLayout.realScreens : SettingsData.getFilteredScreens("notifications")

    function recreateOsdSurfaces() {
        OSDManager.currentOSDsByScreen = ({});
        osdSurfacesLoaded = false;
        osdSurfaceReloadTimer.restart();
    }

    DesktopWidgetLayer {}

    ArchelonEmptyWorkspaceHint {}

    ArchelonDock {}

    ArchelonSnapAssist {}

    ArchelonSwitcher {}

    ArchelonFilePicker {}

    ArchelonBeacon {}

    ArchelonSettings {}

    DesktopWidgetEditor {}

    DesktopContextMenu {
        Component.onCompleted: PopoutService.desktopContextMenu = this
    }

    ArchelonLock {
        id: lock
    }

    // The login screen's copy of your wallpaper, colour and picture.
    GreeterLook {}

    Variants {
        model: ShellLayout.realScreens

        delegate: Loader {
            id: fadeWindowLoader
            required property var modelData
            readonly property FadeToLockWindow loadedWindow: item as FadeToLockWindow
            active: SettingsData.fadeToLockEnabled
            asynchronous: false

            sourceComponent: FadeToLockWindow {
                screen: fadeWindowLoader.modelData

                onFadeCompleted: {
                    IdleService.lockRequested();
                }

                onFadeCancelled: {
                    root.log.debug("Fade to lock cancelled by user on screen:", fadeWindowLoader.modelData.name);
                }
            }

            Connections {
                target: IdleService
                enabled: fadeWindowLoader.loadedWindow !== null

                function onFadeToLockRequested() {
                    if (fadeWindowLoader.loadedWindow) {
                        fadeWindowLoader.loadedWindow.startFade();
                    }
                }

                function onCancelFadeToLock() {
                    if (fadeWindowLoader.loadedWindow) {
                        fadeWindowLoader.loadedWindow.cancelFade();
                    }
                }

                function onDismissFadeToLock() {
                    if (fadeWindowLoader.loadedWindow) {
                        fadeWindowLoader.loadedWindow.dismiss();
                    }
                }
            }
        }
    }

    Variants {
        model: ShellLayout.realScreens

        delegate: Loader {
            id: fadeDpmsWindowLoader
            required property var modelData
            readonly property FadeToDpmsWindow loadedWindow: item as FadeToDpmsWindow
            active: SettingsData.fadeToDpmsEnabled
            asynchronous: false

            sourceComponent: FadeToDpmsWindow {
                screen: fadeDpmsWindowLoader.modelData

                onFadeCompleted: {
                    IdleService.requestMonitorOff();
                }

                onFadeCancelled: {
                    root.log.debug("Fade to DPMS cancelled by user on screen:", fadeDpmsWindowLoader.modelData.name);
                }
            }

            Connections {
                target: IdleService
                enabled: fadeDpmsWindowLoader.loadedWindow !== null

                function onFadeToDpmsRequested() {
                    if (fadeDpmsWindowLoader.loadedWindow) {
                        fadeDpmsWindowLoader.loadedWindow.startFade();
                    }
                }

                function onCancelFadeToDpms() {
                    if (fadeDpmsWindowLoader.loadedWindow) {
                        fadeDpmsWindowLoader.loadedWindow.cancelFade();
                    }
                }

                function onRequestMonitorOn() {
                    if (!fadeDpmsWindowLoader.loadedWindow)
                        return;
                    fadeDpmsWindowLoader.loadedWindow.cancelFade();
                }

                function onMonitorsOffChanged() {
                    if (IdleService.monitorsOff)
                        return;
                    if (!fadeDpmsWindowLoader.loadedWindow)
                        return;
                    fadeDpmsWindowLoader.loadedWindow.dismiss();
                }
            }
        }
    }

    Timer {
        id: loginSoundTimer
        // Half a second delay before playing login sound, otherwise the sound may be cut off
        // 50 is the minimum that seems to work, but 500 is safer
        interval: 500
        repeat: false
        onTriggered: {
            AudioService.playLoginSoundIfApplicable();
        }
    }

    Timer {
        id: osdResumeRecreateTimer
        interval: 400
        repeat: false
        onTriggered: {
            root.recreateOsdSurfaces();
            root.pendingOsdResumeReloads--;

            if (root.pendingOsdResumeReloads <= 0) {
                root.pendingOsdResumeReloads = 0;
                interval = 400;
                return;
            }

            interval = 1400;
            restart();
        }
    }

    Timer {
        id: osdSurfaceReloadTimer
        interval: 120
        repeat: false
        onTriggered: root.osdSurfacesLoaded = true
    }

    Timer {
        id: osdStartupTimer
        interval: 1000
        repeat: false
        onTriggered: root.osdSurfacesLoaded = true
    }

    Component.onCompleted: {
        loginSoundTimer.start();
        osdStartupTimer.start();
        if (SettingsData.controlCenterWidgets.some(widget => widget.id === "diskUsage" && widget.enabled !== false))
            DgopService.initializeDiskMounts();
        if (SettingsData.controlCenterWidgets.some(widget => widget.id === "user" && widget.enabled !== false && widget.uptime !== false))
            DgopService.dgopAvailable;

        // These are dummy references just to trigger the singletons onCompleted to trigger
        PolkitService.polkitAvailable;
        DisplayConfigState.hasOutputBackend;
        PortalService.systemColorScheme;
        DesktopService.isSystemd;
        TrashService.count;
        WallpaperCyclingService.cyclingActive;
        ThemeAutoService.active;
        WellbeingService.tracking;
    }

    Loader {
        id: dankDashPopoutLoader

        active: false
        asynchronous: false

        Component.onCompleted: {
            PopoutService.dankDashPopoutLoader = dankDashPopoutLoader;
        }

        onLoaded: {
            if (item) {
                PopoutService.dankDashPopout = item;
                PopoutService._onDankDashPopoutLoaded();
            }
        }

        sourceComponent: Component {
            // Today (Modules/ArchelonPopouts), in place of the old dashboard.
            ArchelonToday {
                id: dankDashPopout

                onPopoutClosed: PopoutService._scheduleUnload("dankDash")
            }
        }
    }

    LazyLoader {
        id: emptyTrashConfirmLoader
        active: false
        readonly property ConfirmModal loadedModal: item as ConfirmModal

        ConfirmModal {
            id: emptyTrashConfirm
        }
    }

    Connections {
        target: TrashService
        function onEmptyTrashConfirmRequested(itemCount) {
            emptyTrashConfirmLoader.active = true;
            if (!emptyTrashConfirmLoader.loadedModal)
                return;
            emptyTrashConfirmLoader.loadedModal.showWithOptions({
                title: I18n.tr("Empty Trash"),
                message: I18n.tr("Permanently delete %1 item(s)? This cannot be undone.", "empty trash confirmation message, %1 is a count").arg(itemCount),
                confirmText: I18n.tr("Empty"),
                cancelText: I18n.tr("Cancel"),
                danger: true,
                onConfirm: () => TrashService.emptyTrash()
            });
        }
    }

    LazyLoader {
        id: notificationCenterLoader

        active: false

        Component.onCompleted: {
            PopoutService.notificationCenterLoader = notificationCenterLoader;
        }

        ArchelonNotificationCenter {
            id: notificationCenter
            onPopoutClosed: PopoutService.unloadNotificationCenter()

            Component.onCompleted: {
                PopoutService.notificationCenterPopout = notificationCenter;
            }
        }
    }

    Variants {
        model: root.notificationPopupScreens

        delegate: ArchelonNotificationPopups {}
    }

    LazyLoader {
        id: controlCenterLoader

        active: false

        property LazyLoader powerModalLoaderRef: powerMenuModalLoader

        Component.onCompleted: {
            PopoutService.controlCenterLoader = controlCenterLoader;
        }

        // Archelon's own control centre (Modules/ArchelonControlCenter).
        ArchelonControlCenter {
            id: controlCenterPopout
            powerMenuModalLoader: controlCenterLoader.powerModalLoaderRef
            onPopoutClosed: PopoutService.unloadControlCenter()

            onLockRequested: {
                lock.activate();
            }

            Component.onCompleted: {
                PopoutService.controlCenterPopout = controlCenterPopout;
            }
        }
    }

    LazyLoader {
        id: wifiPasswordModalLoader
        active: false
        readonly property var loadedModal: item

        Component.onCompleted: {
            PopoutService.wifiPasswordModalLoader = wifiPasswordModalLoader;
        }

        WifiPasswordDialog {
            id: wifiPasswordModalItem

            Component.onCompleted: {
                PopoutService.wifiPasswordModal = wifiPasswordModalItem;
            }
        }
    }

    LazyLoader {
        id: wifiQRCodeModalLoader
        active: false

        Component.onCompleted: {
            PopoutService.wifiQRCodeModalLoader = wifiQRCodeModalLoader;
        }

        WifiQRCodeDialog {
            id: wifiQRCodeModalItem

            Component.onCompleted: {
                PopoutService.wifiQRCodeModal = wifiQRCodeModalItem;
            }
        }
    }

    LazyLoader {
        id: qrGeneratorModalLoader
        active: false

        Component.onCompleted: {
            PopoutService.qrGeneratorModalLoader = qrGeneratorModalLoader;
        }

        QRGeneratorDialog {
            id: qrGeneratorModalItem

            Component.onCompleted: {
                PopoutService.qrGeneratorModal = qrGeneratorModalItem;
            }
        }
    }

    LazyLoader {
        id: polkitAuthModalLoader
        active: false
        readonly property PolkitAuthModal loadedModal: item as PolkitAuthModal

        PolkitAuthModal {
            id: polkitAuthModal

            Component.onCompleted: {
                PopoutService.polkitAuthModal = polkitAuthModal;
            }
        }
    }

    Connections {
        target: PolkitService.agent
        enabled: PolkitService.polkitAvailable

        function onAuthenticationRequestStarted() {
            polkitAuthModalLoader.active = true;
            if (polkitAuthModalLoader.loadedModal)
                polkitAuthModalLoader.loadedModal.show();
        }
    }

    // Always there: it answers the Bluetooth agent's pairing requests.
    LazyLoader {
        id: bluetoothPairingModalLoader
        active: true

        Component.onCompleted: PopoutService.bluetoothPairingModalLoader = bluetoothPairingModalLoader

        BluetoothPairingDialog {
            id: bluetoothPairingModal

            Component.onCompleted: {
                PopoutService.bluetoothPairingModal = bluetoothPairingModal;
            }
        }
    }

    property string lastCredentialsToken: ""
    property var lastCredentialsTime: 0

    Connections {
        target: NetworkService

        function onCredentialsNeeded(token, ssid, setting, fields, hints, reason, connType, connName, vpnService, fieldsInfo) {
            const alreadyShown = wifiPasswordModalLoader.loadedModal && wifiPasswordModalLoader.loadedModal.shouldBeVisible;
            if (alreadyShown && token === root.lastCredentialsToken)
                return;

            wifiPasswordModalLoader.active = true;
            if (!wifiPasswordModalLoader.loadedModal)
                return;

            if (alreadyShown && root.lastCredentialsToken !== "" && root.lastCredentialsToken !== token)
                NetworkService.cancelCredentials(root.lastCredentialsToken);

            root.lastCredentialsToken = token;
            root.lastCredentialsTime = Date.now();
            wifiPasswordModalLoader.loadedModal.showFromPrompt(token, ssid, setting, fields, hints, reason, connType, connName, vpnService, fieldsInfo);
        }
    }

    NetworkInfoDialog {
        Component.onCompleted: PopoutService.networkInfoModal = this
    }

    LazyLoader {
        id: batteryPopoutLoader

        active: false

        Component.onCompleted: {
            PopoutService.batteryPopoutLoader = batteryPopoutLoader;
        }

        ArchelonBattery {
            id: batteryPopout
            onPopoutClosed: PopoutService.unloadBattery()

            Component.onCompleted: {
                PopoutService.batteryPopout = batteryPopout;
            }
        }
    }

    LazyLoader {
        id: vpnPopoutLoader

        active: false

        Component.onCompleted: {
            PopoutService.vpnPopoutLoader = vpnPopoutLoader;
        }

        ArchelonVpn {
            id: vpnPopout
            onPopoutClosed: PopoutService.unloadVpn()

            Component.onCompleted: {
                PopoutService.vpnPopout = vpnPopout;
            }
        }
    }

    LazyLoader {
        id: colorPickerPopoutLoader

        active: false

        Component.onCompleted: {
            PopoutService.colorPickerPopoutLoader = colorPickerPopoutLoader;
        }

        ColorPickerPopout {
            id: colorPickerPopout
            onPopoutClosed: PopoutService.unloadColorPicker()

            Component.onCompleted: {
                PopoutService.colorPickerPopout = colorPickerPopout;
            }
        }
    }

    LazyLoader {
        id: processListPopoutLoader

        active: false

        Component.onCompleted: {
            PopoutService.processListPopoutLoader = processListPopoutLoader;
        }

        ProcessPopout {
            id: processListPopout
            onPopoutClosed: PopoutService.unloadProcessListPopout()

            Component.onCompleted: {
                PopoutService.processListPopout = processListPopout;
            }
        }
    }

    // The app drawer, the old launcher and the DMS launcher bar are Beacon now (PopoutService
    // sends their calls there); the clipboard popout is the clipboard history below.
    ClipboardHistory {
        id: clipboardHistoryModalPopup

        Component.onCompleted: {
            PopoutService.clipboardHistoryModal = clipboardHistoryModalPopup;
        }
    }

    // `archelon-shell ipc call notifications ...` (the old centred modal is gone: it opens the centre).
    ArchelonNotificationIpc {}

    // "Open with…" for links (the browser picker) and files (the app picker).
    LazyLoader {
        id: openWithLoader
        active: false
        OpenWithDialog {}
    }

    // `archelon-shell ipc call openWith url <link>` / `... file <path> <mime type>`: what
    // archelon-open-with (dms-open.desktop, the "ask each time" default app) runs.
    IpcHandler {
        target: "openWith"

        function url(link: string): string {
            if (!link)
                return "ERROR: no link";
            root.openUrlWith(link);
            return "SUCCESS";
        }

        function file(path: string, mimeType: string): string {
            if (!path)
                return "ERROR: no file";
            root.openFileWith({ target: path, mimeType: mimeType || "" });
            return "SUCCESS";
        }
    }

    function openFileWith(data) {
        root.log.debug("App picker requested with data:", JSON.stringify(data));
        if (!data || !data.target) {
            root.log.warn("Invalid app picker request data");
            return;
        }
        openWithLoader.active = true;
        openWithLoader.item?.openFile(data);
    }

    function openUrlWith(url) {
        if (url.startsWith("dms://theme/install/")) {
            const themeId = url.replace("dms://theme/install/", "").split(/[?#]/)[0];
            if (themeId) {
                PopoutService.pendingThemeInstall = themeId;
                PopoutService.openSettingsWithTab("theme");
            }
            return;
        }
        // DMS plugins are gone; drop their install links instead of handing them to a browser.
        if (url.startsWith("dms://plugin/"))
            return;
        if (url.startsWith("dms://wallpaper/install/")) {
            const payload = url.replace("dms://wallpaper/install/", "").split(/[?#]/)[0];
            if (payload) {
                PopoutService.pendingWallpaperInstall = payload;
                PopoutService.openSettingsWithTab("wallpaper");
            }
            return;
        }
        openWithLoader.active = true;
        openWithLoader.item?.openUrl(url);
    }

    Connections {
        target: SessionService

        function onSessionResumed() {
            root.pendingOsdResumeReloads = 2;
            osdResumeRecreateTimer.interval = 400;
            osdResumeRecreateTimer.restart();
        }
    }

    ColorPickerModal {
        id: colorPickerModal

        Component.onCompleted: {
            PopoutService.colorPickerModal = colorPickerModal;
        }
    }

    LazyLoader {
        id: workspaceRenameModalLoader

        active: false

        WorkspaceRenameDialog {
            id: workspaceRenameModal
        }
    }

    LazyLoader {
        id: windowRuleModalLoader

        active: false

        Component.onCompleted: PopoutService.windowRuleModalLoader = windowRuleModalLoader

        WindowRuleModal {
            id: windowRuleModal
        }
    }

    LazyLoader {
        id: processListModalLoader

        active: false

        Component.onCompleted: PopoutService.processListModalLoader = processListModalLoader

        ProcessMonitor {
            id: processListModal
            property bool wasShown: false

            Component.onCompleted: {
                PopoutService.processListModal = processListModal;
            }

            onVisibleChanged: {
                if (visible) {
                    wasShown = true;
                } else if (wasShown) {
                    PopoutService.unloadProcessListModal();
                }
            }
        }
    }

    LazyLoader {
        id: systemUpdateLoader

        active: false

        Component.onCompleted: {
            PopoutService.systemUpdateLoader = systemUpdateLoader;
        }

        ArchelonUpdates {
            id: systemUpdatePopout
            onPopoutClosed: PopoutService.unloadSystemUpdate()

            Component.onCompleted: {
                PopoutService.systemUpdatePopout = systemUpdatePopout;
            }
        }
    }

    Variants {
        id: notepadSlideoutVariants
        model: SettingsData.getFilteredScreens("notepad")

        delegate: DSlideout {
            id: notepadSlideout
            title: I18n.tr("Notepad")
            slideoutWidth: 480
            expandable: true
            expandedWidthValue: 960
            edgeGap: SettingsData.notepadEffectiveEdgeGap
            frameSurfaceEnabled: true
            slideEdge: SettingsData.notepadSlideoutSide
            customTransparency: Theme.notepadTransparency

            onIsVisibleChanged: {
                if (isVisible)
                    PopoutService.notepadPopout?.hide();
            }

            content: Component {
                Notepad {
                    slideout: notepadSlideout
                    onHideRequested: notepadSlideout.hide()
                    onPopoutRequested: {
                        notepadSlideout.hide();
                        PopoutService.openNotepadPopout();
                    }
                }
            }

            function toggle() {
                if (isVisible) {
                    hide();
                } else {
                    show();
                }
            }
        }

        onInstancesChanged: PopoutService.notepadSlideouts = instances
        Component.onCompleted: PopoutService.notepadSlideouts = instances
    }

    LazyLoader {
        id: notepadPopoutLoader
        active: false

        Component.onCompleted: {
            PopoutService.notepadPopoutLoader = notepadPopoutLoader;
        }

        onActiveChanged: {
            if (active && item) {
                PopoutService.notepadPopout = item;
                PopoutService._onNotepadPopoutLoaded();
            }
        }

        NotepadPopoutWindow {}
    }

    LazyLoader {
        id: powerMenuModalLoader

        active: false

        Component.onCompleted: {
            PopoutService.powerMenuModalLoader = powerMenuModalLoader;
        }

        ArchelonPowerMenuModal {
            id: powerMenuModal

            onPowerActionRequested: (action, title, message) => root._executePowerAction(action)
            onLockRequested: root._lockFromPowerMenu()
            onSwitchUserRequested: root._switchUserFromPowerMenu()

            Component.onCompleted: {
                PopoutService.powerMenuModal = powerMenuModal;
            }
        }
    }

    function _executePowerAction(action) {
        PopoutService.closeControlCenter();
        SessionService.executePowerAction(action);
    }

    function _lockFromPowerMenu() {
        PopoutService.closeControlCenter();
        lock.activate();
    }

    function _switchUserFromPowerMenu() {
        PopoutService.openSwitchUser();
    }

    LazyLoader {
        id: powerMenuPopoutLoader

        active: false

        Component.onCompleted: {
            PopoutService.powerMenuPopoutLoader = powerMenuPopoutLoader;
        }

        ArchelonPowerMenu {
            id: powerMenuPopout

            onPowerActionRequested: action => root._executePowerAction(action)
            onLockRequested: root._lockFromPowerMenu()
            onSwitchUserRequested: root._switchUserFromPowerMenu()
            onPopoutClosed: PopoutService.unloadPowerMenuPopout()

            Component.onCompleted: {
                PopoutService.powerMenuPopout = powerMenuPopout;
            }
        }
    }

    LazyLoader {
        id: durationPopoutLoader

        active: false

        Component.onCompleted: {
            PopoutService.durationPopoutLoader = durationPopoutLoader;
        }

        ArchelonDuration {
            id: durationPopout
            onPopoutClosed: PopoutService.unloadDurationPopout()

            Component.onCompleted: {
                PopoutService.durationPopout = durationPopout;
            }
        }
    }

    LazyLoader {
        id: switchUserModalLoader

        active: false
        readonly property var loadedModal: item

        Component.onCompleted: PopoutService.switchUserModalLoader = switchUserModalLoader

        SwitchUserDialog {
            id: switchUserModal
        }
    }

    LazyLoader {
        id: hyprKeybindsModalLoader

        active: false

        Component.onCompleted: PopoutService.keybindsModalLoader = hyprKeybindsModalLoader

        KeybindsDialog {
            id: keybindsModal

            Component.onCompleted: PopoutService.keybindsModal = keybindsModal
        }
    }

    LazyLoader {
        id: powerProfileModalLoader

        active: false

        PowerModeDialog {
            id: powerProfileModal

            Component.onCompleted: {
                PopoutService.powerProfileModal = powerProfileModal;
            }
        }

        Component.onCompleted: {
            PopoutService.powerProfileModalLoader = powerProfileModalLoader;
        }
    }

    DMSShellIPC {
        processListModalLoaderRef: processListModalLoader
        controlCenterLoaderRef: controlCenterLoader
        dankDashPopoutLoaderRef: dankDashPopoutLoader
        notepadSlideoutVariantsRef: notepadSlideoutVariants
        hyprKeybindsModalLoaderRef: hyprKeybindsModalLoader
        dankBarRepeater: root.core?.dankBarRepeater ?? null
        hyprlandOverviewLoader: root.core?.hyprlandOverviewLoader ?? null
        workspaceRenameModalLoaderRef: workspaceRenameModalLoader
        windowRuleModalLoaderRef: windowRuleModalLoader
    }

    ArchelonToasts {}

    // "Keep these display settings?" after any display change; goes back by itself.
    DisplayConfirm {}
    CaptureOverlay {}

    Loader {
        id: osdSurfacesLoader
        active: root.osdSurfacesLoaded
        asynchronous: false

        // Archelon's indicators: every kind in one place, its own switch in Settings.
        sourceComponent: Component {
            ArchelonOsd {
                screens: SettingsData.getFilteredScreens("osd")
                systemScreens: SettingsData.getFilteredScreens("osd")
            }
        }
    }
}
