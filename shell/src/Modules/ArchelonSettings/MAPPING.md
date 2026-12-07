# Archelon Settings: where the old controls went

The old Settings window had 76 pages and 1,269 controls (from the inventory of
`shell/src/Modules/Settings/`). Every one is listed below, by old page, with where it is now
in `schema.js`, or why it was dropped.

Since then the old dashboard, island, dock and screen frame were deleted with the rest of the
forked UI, so their rows below (`DashboardTabs`, `dashTabPosition`, `dashTabsEvenlySpaced`,
`frameEnabled` and the frame sliders) are no longer in `schema.js`; the same goes for the old
launcher's built-in plugin settings (`builtInPluginSettings`, `launcherPluginOrder`, ...).

| | Controls |
|---|---|
| Kept on a section's main page | 87 |
| Moved to a sub-page (`advanced`, `desktop/bar`, `notifications/osd`) | 275 |
| Handled inside a `custom` component | 514 |
| Dropped | 393 |
| **Total** | **1,269** |

Several old controls often became one row (an old toggle-plus-slider pair can be two rows here;
the old "Light/Dark" control on two pages is one), so these are control counts, not row counts.
`schema.js` has 451 rows (headings excluded) in 14 sections.

Why the 393 were dropped: Dynamic Island and the Dot (116, Archelon uses the standard bar), the
dock (63, hidden on Archelon), navigation rows and hub pages (55), niri/MangoWC-only (34),
upstream links, branding and the DMS changelog feed (16), matugen seed/scheme/source-screen
controls and per-surface tints that fight `archelon-theme` (14), static notes and previews (11),
compositor include banners (7, Archelon always includes the DMS files), DMS's own
package-upgrade UI and its options (11; Archelon upgrades through `archelon-update`), duplicates
(8), developer-only fields (custom PAM paths, custom update commands, an IPC copy helper: 9),
and niche fine-tuning (the rest: focus ring width, wobble physics, lyric/weather provider order,
frame tweaks, per-indicator OSD positions, xray toggles that live only in a generated file...).

## Notes for the renderer

**Row extensions beyond SCHEMA.md** (the only ones):

| Field | On | Means |
|---|---|---|
| `scale` | slider | shown value = stored × scale; write shown ÷ scale. Used for 0..1 fractions shown as % (`popupTransparency`, `fontScale`, `bar:transparency`, `session:displayGamma`...). `min`/`max`/`step` are in shown units. |
| `offValue`, `fallback`, `offLabel` | slider | the stored value that means "not set" (`-1` for the Hyprland gap/border/radius overrides and `bar:barInsetPadding`, `0` for key repeat and `bar:shadowIntensity`). Draw a switch with the slider: off writes `offValue` and shows `offLabel` (default "Auto"); on writes `fallback` (or `min`). `when: "bar:shadowIntensity"` relies on 0 being falsy. |
| `keys` | custom FontPicker | which font keys it edits (`["fontFamily","monoFontFamily","displayFontFamily"]`, or `["lockScreenFontFamily"]`) |
| `kind` | custom AudioDevices | `"output"` / `"input"` |
| `show` | custom WifiList | `"hotspot"`: only the hotspot part (network/advanced) |
| `target` | custom WallpaperPicker | `"lock"`: edits `lockScreenWallpaperPath` (Lock section) |
| `compact` | custom BarList | the bar chooser only, at the top of desktop/bar |

- A choice whose stored value is not among its options (a custom date format, an XKB option
  string, an idle time set by hand) should show the raw value, not a blank.
- `when` holds one condition. Every key used in a `when` is also a row, except the `cmd:` flags below.
- `bar:` rows edit the bar chosen in `BarList` (desktop main page and desktop/bar).
- Old page names: `settings.js` OLD_PAGES sends `multiplexers` to `apps`; its rows are now in
  `beacon/advanced` ("Terminal sessions"), so it should point at `beacon`.

### `cmd:` keys

ArchelonSettings.qml writes `cmd:` keys through its `commands` table (so these rows carry no `after`).

| Key | Read | Write |
|---|---|---|
| `cmd:mode` | `SessionData.isLightMode ? "light" : "dark"` (already in ArchelonSettings.qml) | `archelon-theme <dark\|light>` (already there) |
| `cmd:autoUpdate` | `archelon-update --status` JSON field `auto` | `archelon-update --auto on\|off` |
| `cmd:networkPreference` | `NetworkService.userPreference` | `NetworkService.setNetworkPreference(v)` (not a command; options auto/ethernet/wifi/cellular) |
| `cmd:hasBattery` | `BatteryService.batteryAvailable` | read-only flag for `when` |
| `cmd:greeterAvailable` | `GreeterService.available` (after `GreeterService.ensureDetected()`); Archelon ships greetd + tuigreet, so this is false unless dms-greeter is installed | read-only flag for `when` |

`cmd:theme` (in ArchelonSettings.qml) is not a row: the ThemeColours component uses it.

### `after:` names (run after the value is written)

| Name | Must call |
|---|---|
| `testNotification` | `NotificationService.sendTestNotifications()` (after notificationPopupPosition, notificationSummaryFontSize, notificationBodyFontSize, as the old setters did) |
| `setDoNotDisturb` | `SessionData.setDoNotDisturb(value)`: keeps the screen-share hold logic that a plain `SessionData.set("doNotDisturb")` skips. The plain write can be skipped when this runs. |
| `applyMonoAudio` | `AudioService.setMonoSetting(value, ok => { if (!ok) SettingsData.set("audioMono", !value) })` (pactl/wpctl; revert on failure) |
| `applyDisplayGamma` | `NightModeService.setDisplayGamma(value)` (value already unscaled, e.g. 1.2) |
| `applyDisplayContrast` | `NightModeService.setDisplayContrast(value)` |
| `applyUpdaterInterval` | `SystemUpdateService.setInterval(value)` |

Everything else the old setters did happens inside `SettingsData.set`/`SessionData.set` already
(SettingsSpec `onChange` hooks: updateCompositorLayout, updateCompositorInput,
markGreeterSyncPending, scheduleGreeterAutoLoginSync, scheduleAuthApply, applyDensityPresets,
applyInterfaceStyle, updateBlurStrength, applyStoredIconTheme, syncLauncherHistory).

### `call:` names (action rows)

| Name | Must run |
|---|---|
| `testNotification` | `NotificationService.sendTestNotifications()` (already in ArchelonSettings.qml) |
| `nextWallpaper` | `WallpaperCyclingService.cycleNextManually()` (per-screen wallpapers: `cycleNextForMonitor(screen)`) |
| `showShortcutCheatsheet` | `PopoutService.showKeybindsModal()` |
| `clearLauncherHistory` | `AppUsageHistoryData.clear()` (row has `confirm: true`) |
| `applyChargeLimit` | `["pkexec", "sh", "-c", <BatteryTab.qml applyLimitProcess script>]`: writes `SettingsData.batteryChargeLimit` to the first of `charge_control_end_threshold`, `charge_stop_threshold`, `charge_control_limit_max` found in each `/sys/class/power_supply/BAT*`; exit 2 = no threshold file ("not supported on this laptop") |

### Custom components

Names from the brief, plus six new ones (marked **new**).

| Component | Section | Replaces (old page / file) | Services, commands |
|---|---|---|---|
| WifiList | network (+ `show:"hotspot"` in network/advanced) | network_wifi (NetworkWifiTab.qml) | NetworkService (toggleWifiRadio, setWifiDeviceOverride, scanWifi, wifiNetworks, savedWifiNetworks, setWifiAutoconnect, hotspot*: configureHotspot, startHotspot, stopHotspot), WifiConnectionActions, PopoutService.showHiddenNetworkModal, CacheData.wifiNetworkPins |
| EthernetList | network | network_ethernet (NetworkEthernetTab.qml) | NetworkService.ethernetDevices, wiredConnections, disconnectEthernetDevice, connectToSpecificWiredConfig, fetchWiredNetworkInfo |
| VpnList | network | network_vpn (NetworkVpnTab.qml, ControlCenter VpnProfileDelegate) | NetworkService.profiles/toggleVpn, VPNService.getConfig/updateConfig/setCredentials/deleteVpn/importVpn |
| **CellularList** (new) | network/advanced | network_cellular (NetworkCellularTab.qml) | NetworkService.toggleCellularRadio, cellularDevices, cellularConnections, connectCellular, disconnectCellularDevice, connectToSpecificCellularConfig |
| BluetoothDevices | bluetooth | (no old page; the Control Center Bluetooth detail) | BluetoothService (Services/BluetoothService.qml), Quickshell.Bluetooth |
| AudioDevices `kind` | sound | audio (AudioTab.qml, DeviceAliasRow.qml) | AudioService.allNodes/sink/source, setDeviceAlias/removeDeviceAlias, cardForSink, setCardProfile, disabledOutputCards; SessionData hiddenOutputDeviceNames/hiddenInputDeviceNames/deviceMaxVolumes |
| DisplayArrangement | displays | display_config (DisplayConfigTab.qml + DisplayConfig/*), display_widgets display list | DisplayConfigState, WlrOutputService, HyprlandService.generateOutputsConfig, ICCService (applyICC, removeICC, setOutputTemp), profiles in ~/.config/dms/monitors.json, SettingsData.displayProfileAutoSelect, SessionData.activeDisplayProfile, displayShowDisconnected; timed apply/revert |
| NightLight | displays | display_gamma night-mode rows (GammaControlTab.qml), theme_schedule location rows | NightModeService (toggleNightMode, gammaCurrentTemp...), SessionData nightMode* (enabled, temperature, highTemperature, autoEnabled, autoMode, start/end hour/minute, transitionMinutes, useIPLocation, latitude, longitude, locationName), SettingsData.nightModeExcludedApps |
| ThemeColours | appearance | theme / theme_apps / palette_inject (ArchelonColorsTab.qml note) | `archelon-theme <preset\|#rrggbb\|wallpaper>`; current value: `cmd:theme` (themeName() from matugenSeedColor + `archelon-theme list`) |
| WallpaperPicker `target` | appearance; lock (`target:"lock"`) | personalization wallpaper thumb, material presets, per-screen chooser, reset; wallpaper_cycling folder; lock_screen background | SessionData.setWallpaper / setMonitorWallpaper / setMaterialWallpaperPreset / restoreMaterialWallpaperProfiles, WallpaperCyclingService.cycleFromFolder, FileBrowserModal, VideoWallpaperService; lock: SettingsData.lockScreenWallpaperPath |
| FontPicker `keys` | appearance; lock/advanced | typography font rows + preview; lock_screen font | installed font list (SettingsFontDropdownRow); writes the given keys |
| **IconCursorThemes** (new) | appearance/advanced | personalization Icons and Cursor cards | SettingsData.availableIconThemes, setIconThemeForMode, setIconThemePerMode (iconThemeDark/Light/PerMode); availableCursorThemes, setCursorTheme, setCursorSize, cursorSettings.hyprland.{hideOnKeyPress, hideOnTouch, warpOnMonitorChange, inactiveTimeout} (nested object: SettingsData.set("cursorSettings", copy)), updateCompositorCursor |
| BarList `compact` | desktop; desktop/bar | dankbar (BarHubHeader.qml), per-bar display pickers (dankbar_settings#9, display_widgets bar cards), bar selectors | SettingsData.barConfigs, addBarConfig, deleteBarConfig, updateBarConfig ({enabled, name, screenPreferences, showOnLastDisplay, hideOnLastDisplay}), firstFreeEdge, edgeBarConfigCount (max 4); sets the bar the `bar:` rows edit |
| BarWidgets | desktop | dankbar_widgets (WidgetsTab.qml, WidgetPickerWindow) and bar_widget (BarWidgetTab.qml + BarWidgetOptions/*) | BarWidgetCatalog, PluginService.getAllPluginVariants, SettingsData.updateBarConfig({left/center/rightWidgets}), updateBarWidget, widgetOption/widgetDefaults, centeringMode, workspaceNameIcons, systemTrayIconTint* |
| DesktopWidgets | desktop | desktop_widgets (DesktopWidgetsTab.qml + browser/group/instance cards), desktop_widget (DesktopWidgetTab.qml, DesktopWidgetSettings/*) | SettingsData.desktopWidgetInstances/Groups + create/update/remove/duplicate/move, updateDesktopWidgetInstanceConfig, DesktopWidgetRegistry, SessionData widget geometry |
| WindowRules | desktop | window_rules (WindowRulesTab.qml, WindowRuleEditorDialog.qml) | `dms config windowrules list\|add\|update\|remove\|reorder hyprland`, CompositorService.reloadAfterWindowRuleWrite, ToplevelManager |
| **DashboardTabs** (new) | desktop/advanced | dank_dash tab list and DashRegistry option cards; media_player Lyrics | SettingsData.dashTabs, setDashTabOrder, setDashTabEnabled, resetDashTabs, dashOptions via DashRegistry.option/setOption, PopoutService.openDankDashEditor |
| NotificationRules | notifications | notification_rules (NotificationRulesTab.qml, NotificationRuleEditorDialog.qml), notifications DND bypass list | SettingsData.notificationRules, getDefaultNotificationRules, setAppDndBypass, pendingNotificationRule, NotificationService.formatRuleRemaining |
| KeyboardLayouts | input | keyboard layouts/variant rows and the switch-layout presets | SettingsData.keyboardLayouts, keyboardVariants; switch presets write keyboardOptions (grp:alt_shift_toggle / grp:shifts_toggle / grp:caps_toggle), keeping other options in the string |
| Shortcuts | input | keybinds (KeybindsTab.qml, KeybindEditorDialog.qml); launcher shortcut rows | KeybindsService (`dms keybinds show\|set\|remove\|reset hyprland`), KeybindActions.js, KeyUtils.js |
| PluginList | beacon | plugins (PluginsHubHeader.qml, PluginBrowser), plugins_manage, plugin:&lt;id&gt; pages, launcher built-in plugins / plugin order / triggers | PluginService, SettingsData.builtInPluginSettings, setLauncherPluginOrder, setPluginAllowWithoutTrigger, pluginSettings; Archelon's own `archelon-plugin list\|install\|enable\|disable\|remove` |
| LauncherHiddenApps | beacon | launcher Hidden apps + App customizations | SessionData.hiddenApps, appOverrides (hide/unhide, reset) |
| **PowerMenuActions** (new) | power/advanced | power_sleep power-menu action toggles and Reboot targets | SettingsData.powerMenuActions (array of reboot/logout/poweroff/lock/suspend/restart/switchuser/hibernate/softreboot; hibernate only if SessionService.hibernateSupported, softreboot if softRebootSupported), powerMenuBootEntries, BootEntryService |
| LockWidgets | lock | lock_screen widget list + LockWidgetSettings/*, greeter widget list, notifications "Lock screen content", weather "Lock screen" | SettingsData.lockScreenWidgetInstances, greeterWidgetInstances, resetLockScreenWidgets, resetGreeterWidgets, updateDesktopWidgetInstance(Config), SessionService.lockEditorRequested / greeterEditorRequested |
| Fingerprint | lock | (new; archelon-fingerprint was CLI-only) | `archelon-fingerprint status` (read), `setup`, `add`, `off` (terminal: they ask for a password and a finger); it also sets SettingsData.enableFprint via archelon-shell ipc |
| GreeterSync | lock (when cmd:greeterAvailable) | greeter status/sync/unlink and the Apply/Revert FAB (GreeterTab.qml, GreeterSyncFabBar.qml) | GreeterService.sync/unlink, `dms-greeter status\|sync --yes\|unlink --yes`, SessionData.greeterSyncPending, SettingsData.revertGreeterSyncPending |
| UserList | lock | user_accounts profile picture, users, user_create | PortalService.setProfileImage, UsersService (users, createUser, deleteUser, setAdmin, setGreeterAccess; all pkexec), PolkitService.polkitAvailable |
| Firewall | security | (new) | suggested: `pkexec ufw status verbose`, `pkexec ufw allow\|delete <port>/tcp`, `pkexec ufw enable\|disable` |
| SecureBoot | security | (new) | `archelon-secureboot` (status), `prepare`, `firmware`, `enroll`, `undo` (terminal) |
| AppArmor | security | (new) | suggested: `aa-enabled`; profile counts from `pkexec aa-status --json` (read-only) |
| DockerSudo | security | (new) | `archelon-docker-sudoless` (status), `on`, `off` (takes effect after logging in again) |
| ClipboardSettings | security | clipboard history card + visible entry actions | ClipboardService.config / setConfig({disabled, maxHistory, maxEntrySize, autoClearDays, maxPinned, clearAtStartup}); SettingsData.clipboardVisibleEntryActions |
| Wellbeing | security | wellbeing (DigitalWellbeingTab.qml) | WellbeingService (summary, setAppLimit, appLimitMinutes, clearHistory), SettingsData.wellbeingDailyLimit, wellbeingAppLimits |
| DefaultApps | apps | default_apps (DefaultAppsTab.qml); the Terminal pickers of launcher and updater | DesktopService.getDefaultApp / getHandlersForMimeType / setDefaultAppForMimes (mimeMapping), ~/.config/xdg-terminals.list, SessionData.terminalOverride + probeTerminals |
| AutostartList | apps | autostart (AutoStartTab.qml) | ~/.config/autostart/*.desktop (add, Hidden=, remove), tray-fix systemd override |
| RunningApps | apps/advanced | running_apps (RunningAppsTab.qml) | SettingsData.appIdSubstitutions, update/remove/resetAppIdSubstitution |
| **Language** (new) | system | locale (LocaleTab.qml) | SessionData.locale, timeLocale; options "" (system) + I18n.presentLocales |
| **WeatherLocation** (new) | system | weather location search and coordinates | SettingsData.setWeatherLocation(displayName, coordinates) → SessionData.weatherLocation / weatherCoordinates |
| UpdateStatus | system | updater ArchelonUpdateCard + release hero | `archelon-update --status` (JSON: version, commit, latest, behind, pending, system, needed, auto, notesUrl, unfinished, error); Update: `archelon-update` in a terminal (ghostty -e); release notes: notesUrl |
| Rollback | system | (new) | `archelon-rollback` (list), `archelon-rollback <n>`, `--undo` (terminal; restart to finish); only on btrfs + snapper installs |
| Printers | system | printers (PrinterTab.qml) | CupsService (devices, PPDs, createPrinter, pause/resume, jobs, classes) |
| About | system | about hero, intro, backend version, licence | /etc/os-release, Quickshell version (`quickshell --version`), hardware info |

### Rows that are new (not in the old window)

`cmd:autoUpdate` was in the Archelon update card; ThemeColours, Fingerprint,
Firewall, SecureBoot, AppArmor, DockerSudo, Rollback and the `cmd:hasBattery` /
`cmd:greeterAvailable` gates are new. Everything else traces to an old control below.

## Old pages

### `personalization` (Wallpaper)

45 controls: 3 main, 4 advanced, 15 custom, 23 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Display |  | custom: WallpaperPicker @ appearance (screen chooser for per-screen wallpapers) |
| 2 | Wallpaper preview (thumb with Browse / Pick color / Clear) | `SessionData.wallpaperPath` | custom: WallpaperPicker @ appearance |
| 3 | Light / Dark | `SessionData.isLightMode` | main: appearance › Mode (cmd:mode → archelon-theme dark|light) |
| 4 | Dark mode |  | dropped: navigation row; the new sections link directly |
| 5 | Theme & colors |  | dropped: hidden in Archelon; replaced by ThemeColours |
| 6 | Material | `SessionData.materialWallpaperProfiles` | custom: WallpaperPicker @ appearance (material wallpapers) |
| 7 | Restore |  | custom: WallpaperPicker @ appearance |
| 8 | Create |  | dropped: upstream link/branding |
| 9 | Fill mode | `SettingsData.wallpaperFillMode` | main: appearance (wallpaperFillMode) |
| 10 | Background color | `SettingsData.wallpaperBackgroundColorMode` | advanced: appearance/advanced (wallpaperBackgroundColorMode, wallpaperBackgroundCustomColor) |
| 11 | Separate light and dark | `SessionData.perModeWallpaper` | advanced: appearance/advanced (session:perModeWallpaper) |
| 12 | Separate per display | `SessionData.perMonitorWallpaper` | advanced: appearance/advanced (session:perMonitorWallpaper) |
| 13 | Use default wallpaper (Reset) |  | custom: WallpaperPicker @ appearance (reset to default) |
| 14 | Matugen source display | `SettingsData.matugenTargetMonitor` | dropped: matugen seed/scheme control; conflicts with archelon-theme (use Appearance › Colour) |
| 15 | Automatic cycling | `SessionData.wallpaperCyclingEnabled` | main: appearance (session:wallpaperCyclingEnabled) |
| 16 | Transition | `SessionData.wallpaperTransition` | advanced: appearance/advanced (session:wallpaperTransition) |
| 17 | Include transitions | `SessionData.includedTransitions` | dropped: transition subset for "Random"; random uses all transitions |
| 18 | Lock screen | `SettingsData.lockScreenWallpaperPath` | dropped: navigation row; the new sections link directly |
| 19 | Blur on overview | `SettingsData.blurWallpaperOnOverview` | dropped: niri-only |
| 20 | Install the matugen package for dynamic theming |  | dropped: matugen seed/scheme control; conflicts with archelon-theme (use Appearance › Colour) |
| 21 | Dynamic theme is off / Use Dynamic |  | dropped: matugen seed/scheme control; conflicts with archelon-theme (use Appearance › Colour) |
| 22 | A custom seed color overrides this / Remove override | `SettingsData.matugenSeedColor` | dropped: matugen seed/scheme control; conflicts with archelon-theme (use Appearance › Colour) |
| 23 | Seed color | `SessionData.materialWallpaperEntry(target).seed` | dropped: matugen seed/scheme control; conflicts with archelon-theme (use Appearance › Colour) |
| 24 | Hue | `SessionData.materialWallpaperEntry(target).seed` | dropped: matugen seed/scheme control; conflicts with archelon-theme (use Appearance › Colour) |
| 25 | Color previews unavailable / Retry |  | dropped: matugen seed/scheme control; conflicts with archelon-theme (use Appearance › Colour) |
| 26 | Palette style | `SettingsData.matugenScheme` | dropped: matugen seed/scheme control; conflicts with archelon-theme (use Appearance › Colour) |
| 27 | Surface preview |  | dropped: display-only preview |
| 28 | Host | `SettingsData.hostSurfaceColor` | dropped: per-surface colour overrides; archelon-theme sets the colours |
| 29 | Cards | `SettingsData.cardSurfaceColor` | dropped: per-surface colour overrides; archelon-theme sets the colours |
| 30 | Chip | `SettingsData.chipSurfaceColor` | dropped: per-surface colour overrides; archelon-theme sets the colours |
| 31 | Nested chip | `SettingsData.chipSurfaceNestedColor` | dropped: per-surface colour overrides; archelon-theme sets the colours |
| 32 | Tooltip | `SettingsData.tooltipSurfaceColor` | dropped: per-surface colour overrides; archelon-theme sets the colours |
| 33 | Separate light and dark themes | `SettingsData.iconThemePerMode` | custom: IconCursorThemes @ appearance/advanced |
| 34 | Theme | `SettingsData.iconThemeDark` | custom: IconCursorThemes @ appearance/advanced |
| 35 | Dark mode theme | `SettingsData.iconThemeDark` | custom: IconCursorThemes @ appearance/advanced |
| 36 | Light mode theme | `SettingsData.iconThemeLight` | custom: IconCursorThemes @ appearance/advanced |
| 37 | Include setup banner |  | dropped: compositor include banner; Archelon's hyprland.lua always loads the DMS-generated files |
| 38 | Theme | `SettingsData.cursorSettings.theme` | custom: IconCursorThemes @ appearance/advanced |
| 39 | Size | `SettingsData.cursorSettings.size` | custom: IconCursorThemes @ appearance/advanced |
| 40 | Hide cursor when typing | `SettingsData.cursorSettings.niri.hideWhenTyping...` | custom: IconCursorThemes @ appearance/advanced |
| 41 | Hide cursor on touch | `SettingsData.cursorSettings.hyprland.hideOnTouch` | custom: IconCursorThemes @ appearance/advanced |
| 42 | Warp on display change | `SettingsData.cursorSettings.hyprland.warpOnMoni...` | custom: IconCursorThemes @ appearance/advanced |
| 43 | Cursor auto-hide timeout | `SettingsData.cursorSettings.niri.hideAfterInact...` | custom: IconCursorThemes @ appearance/advanced |
| 44 | Use external manager | `SettingsData.screenPreferences.wallpaper` | dropped: "external wallpaper manager" switch (screenPreferences.wallpaper); not used on Archelon |
| 45 | Blur layer | `SettingsData.blurredWallpaperLayer` | dropped: niri-only |

### `theme` (Colours)

1 controls: 0 main, 0 advanced, 1 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Archelon colours note |  | custom: ThemeColours @ appearance (replaces the static archelon-theme note) |

### `theme_apps` (App theming)

1 controls: 0 main, 0 advanced, 1 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Archelon colours note |  | custom: ThemeColours @ appearance (replaces the static archelon-theme note) |

### `palette_inject` (Injected palettes)

1 controls: 0 main, 0 advanced, 1 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Archelon colours note |  | custom: ThemeColours @ appearance (replaces the static archelon-theme note) |

### `theme_schedule` (Dark mode)

9 controls: 0 main, 3 advanced, 4 custom, 2 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Dark mode | `SessionData.isLightMode` | dropped: duplicate of personalization#3 (appearance › Mode) |
| 2 | Automatic control | `SessionData.themeModeAutoEnabled + SessionData....` | advanced: appearance/advanced (session:themeModeAutoEnabled, session:themeModeAutoMode; "from wallpaper" option dropped: matugenSmartMode conflicts with archelon-theme) |
| 3 | Share gamma control settings | `SessionData.themeModeShareGammaSettings` | advanced: appearance/advanced (session:themeModeShareGammaSettings) |
| 4 | Dark mode starts / Light mode starts | `SessionData.themeModeStartHour, themeModeStartM...` | advanced: appearance/advanced (session:themeModeStart/EndHour/Minute sliders) |
| 5 | Use IP Location | `SessionData.nightModeUseIPLocation` | custom: NightLight @ displays (the location is shared with night light) |
| 6 | Manual Coordinates: latitude | `SessionData.latitude` | custom: NightLight @ displays (the location is shared with night light) |
| 7 | Manual Coordinates: longitude | `SessionData.longitude` | custom: NightLight @ displays (the location is shared with night light) |
| 8 | Location search | `SessionData.nightModeLocationName` | custom: NightLight @ displays (the location is shared with night light) |
| 9 | Next Transition | `SessionData.themeModeNextTransition` | dropped: read-only next-transition text |

### `wallpaper_cycling` (Automatic cycling)

10 controls: 2 main, 5 advanced, 2 custom, 1 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Display |  | custom: WallpaperPicker @ appearance (screen chooser) |
| 2 | Current wallpaper: Previous / Next |  | main: appearance › Next wallpaper (call nextWallpaper; "previous" dropped) |
| 3 | Automatic cycling | `SessionData.wallpaperCyclingEnabled` | dropped: duplicate of personalization#15 |
| 4 | Folder (Browse) | `SessionData.wallpaperCyclingFolderPath` | custom: WallpaperPicker @ appearance (cycling folder) |
| 5 | Include subfolders | `SessionData.wallpaperCyclingRecursive` | advanced: appearance/advanced |
| 6 | Random order | `SessionData.wallpaperCyclingRandom` | advanced: appearance/advanced |
| 7 | Advance when a video ends | `SessionData.wallpaperCyclingVideoEnd` | advanced: appearance/advanced |
| 8 | Mode | `SessionData.wallpaperCyclingMode` | advanced: appearance/advanced (session:wallpaperCyclingMode) |
| 9 | Interval | `SessionData.wallpaperCyclingInterval` | main: appearance (session:wallpaperCyclingInterval) |
| 10 | Daily | `SessionData.wallpaperCyclingTime` | advanced: appearance/advanced (session:wallpaperCyclingTime as text) |

### `theme_surfaces` (Interface style)

32 controls: 8 main, 10 advanced, 0 custom, 14 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Style | `SettingsData.interfaceStyle` | advanced: appearance/advanced (interfaceStyle) |
| 2 | Interface density | `SettingsData.density` | advanced: appearance/advanced (density) |
| 3 | Section dividers | `SettingsData.sectionDividerOpacity` | dropped: classic-style divider opacity; niche |
| 4 | Opacity | `SettingsData.popupTransparency` | main: appearance (popupTransparency) |
| 5 | Foreground layers | `SettingsData.blurForegroundLayers` | advanced: appearance/advanced (blurForegroundLayers; its opacity slider dropped) |
| 6 | Layer outline | `SettingsData.blurLayerOutlineOpacity` | dropped: layer outline; niche |
| 7 | Border | `SettingsData.blurBorderEnabled` | main: appearance (blurBorderEnabled; opacity in advanced) |
| 8 | Border color | `SettingsData.blurBorderColor` | advanced: appearance/advanced (blurBorderColor, blurBorderCustomColor) |
| 9 | Controlled by Frame (Border) |  | dropped: static note |
| 10 | Background blur | `SettingsData.blurEnabled` | main: appearance (blurEnabled; strength in advanced) |
| 11 | Your compositor does not support ext-background blur |  | dropped: static note |
| 12 | Xray options are in Compositor → Layout |  | dropped: static note |
| 13 | Shadows | `SettingsData.m3ElevationEnabled` | main: appearance (m3ElevationEnabled) |
| 14 | Corner style | `SettingsData.radiusMode` | main: appearance (radiusMode) |
| 15 | Radius strength | `SettingsData.radiusStrength` | main: appearance (radiusStrength) |
| 16 | Corner radius | `SettingsData.fixedRadius` | main: appearance (fixedRadius) |
| 17 | Override window radius | `SettingsData.<CompositorService.configKey>Layou...` | main: desktop (hyprlandLayoutRadiusOverride) |
| 18 | Focus ring | `SettingsData.focusRingEnabled` | advanced: appearance/advanced (focusRingEnabled) |
| 19 | Thickness | `SettingsData.focusRingWidth` | dropped: focus ring width; niche |
| 20 | Color | `SettingsData.focusRingColor` | dropped: focus ring colour; niche |
| 21 | Scrollbars | `SettingsData.scrollbarsEnabled` | advanced: appearance/advanced (scrollbarsEnabled) |
| 22 | <bar or dock name> Override | `barConfigs[i].followInterfaceStyle / barConfigs...` | advanced: desktop/bar (bar:followInterfaceStyle, bar:transparency); dock cards dropped (dock hidden) |
| 23 | Override | `SettingsData.floatingWindowSyncGlobal` | dropped: opacity/title bars of the shell's own floating windows; niche |
| 24 | Opacity | `SettingsData.floatingWindowTransparency` | dropped: opacity/title bars of the shell's own floating windows; niche |
| 25 | Foreground layers | `SettingsData.floatingWindowForegroundLayers` | dropped: opacity/title bars of the shell's own floating windows; niche |
| 26 | Title bars | `SettingsData.floatingWindowTitleBars` | dropped: opacity/title bars of the shell's own floating windows; niche |
| 27 | Open floating |  | dropped: "open floating" compositor rule for shell windows; niche |
| 28 | Include setup banner (windowrules) |  | dropped: compositor include banner; Archelon's hyprland.lua always loads the DMS-generated files |
| 29 | Button color | `SettingsData.buttonColorMode` | advanced: appearance/advanced (buttonColorMode) |
| 30 | Container saturation | `SettingsData.containerSaturation` | advanced: appearance/advanced (containerSaturation) |
| 31 | Tile color | `SettingsData.controlCenterTileColorMode` | advanced: appearance/advanced (controlCenterTileColorMode) |
| 32 | Icon scale | `SettingsData.controlCenterIconScale` | dropped: quick-settings icon scale; niche |

### `surface_shadows` (Shadows)

18 controls: 0 main, 15 advanced, 1 custom, 2 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Shadows | `SettingsData.m3ElevationEnabled` | dropped: duplicate of theme_surfaces#13 |
| 2 | Intensity | `SettingsData.m3ElevationIntensity` | advanced: appearance/advanced (shadows) |
| 3 | Opacity | `SettingsData.m3ElevationOpacity` | advanced: appearance/advanced (shadows) |
| 4 | Color | `SettingsData.m3ElevationColorMode` | advanced: appearance/advanced (shadows) |
| 5 | Custom color | `SettingsData.m3ElevationCustomColor` | advanced: appearance/advanced (shadows) |
| 6 | Light direction | `SettingsData.m3ElevationLightDirection` | advanced: appearance/advanced (shadows) |
| 7 | Modals | `SettingsData.modalElevationEnabled` | advanced: appearance/advanced (shadows: where) |
| 8 | Popouts | `SettingsData.popoutElevationEnabled` | advanced: appearance/advanced (shadows: where) |
| 9 | Notifications | `SettingsData.notificationPopupShadowEnabled` | advanced: appearance/advanced (shadows: where) |
| 10 | Bars | `SettingsData.barElevationEnabled` | advanced: appearance/advanced (shadows: where) |
| 11 | Bar |  | custom: BarList @ desktop/bar (which bar is edited) |
| 12 | Controlled by Frame |  | dropped: static note |
| 13 | Override | `barConfigs[sel].shadowIntensity` | advanced: desktop/bar (bar:shadowIntensity, off = 0) |
| 14 | Intensity | `barConfigs[sel].shadowIntensity` | advanced: desktop/bar (bar:shadowIntensity) |
| 15 | Opacity | `barConfigs[sel].shadowOpacity` | advanced: desktop/bar |
| 16 | Direction source | `barConfigs[sel].shadowDirectionMode` | advanced: desktop/bar |
| 17 | Direction | `barConfigs[sel].shadowDirection` | advanced: desktop/bar |
| 18 | Color | `barConfigs[sel].shadowColorMode` | advanced: desktop/bar (bar:shadowColorMode, bar:shadowCustomColor) |

### `typography` (Fonts & motion)

17 controls: 3 main, 9 advanced, 4 custom, 1 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Preview |  | custom: FontPicker @ appearance (preview) |
| 2 | Family | `SettingsData.fontFamily` | custom: FontPicker @ appearance |
| 3 | Weight | `SettingsData.fontWeight` | advanced: appearance/advanced (fontWeight) |
| 4 | Scale | `SettingsData.fontScale` | main: appearance (fontScale) |
| 5 | Monospace family | `SettingsData.monoFontFamily` | custom: FontPicker @ appearance |
| 6 | Display family | `SettingsData.displayFontFamily` | custom: FontPicker @ appearance |
| 7 | Motion preview (tap to play) |  | dropped: display-only motion demo |
| 8 | Duration | `SettingsData.animationDuration` | main: appearance (animationDuration) |
| 9 | Spring | `SettingsData.springBounce` | advanced: appearance/advanced |
| 10 | Panel motion | `SettingsData.motionEffect` | advanced: appearance/advanced |
| 11 | Ripple effects | `SettingsData.enableRippleEffects` | advanced: appearance/advanced |
| 12 | Reduce motion | `SettingsData.reduceMotion` | main: appearance (reduceMotion) |
| 13 | Renderer | `SettingsData.textRenderType` | advanced: appearance/advanced |
| 14 | Quality | `SettingsData.textRenderQuality` | advanced: appearance/advanced |
| 15 | Sync popouts and modals | `SettingsData.syncComponentAnimationSpeeds` | advanced: appearance/advanced |
| 16 | Popouts | `SettingsData.popoutAnimationDuration` | advanced: appearance/advanced |
| 17 | Modals | `SettingsData.modalAnimationDuration` | advanced: appearance/advanced |

### `dankbar` (Bar)

8 controls: 0 main, 1 advanced, 3 custom, 4 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Add |  | custom: BarList @ desktop |
| 2 | Bar instance rows (SettingsInstanceRow per barConfig, non-dot) | `SettingsData.barConfigs` | custom: BarList @ desktop |
| 3 | Keyboard shortcuts |  | dropped: navigation row; the new sections link directly |
| 4 | Name | `barConfig.name` | custom: BarList @ desktop (rename) |
| 5 | Layout | `SettingsData.frameEnabled / barConfig.island` | advanced: desktop/advanced (frameEnabled); "island" layout dropped |
| 6 | General |  | dropped: navigation row; the new sections link directly |
| 7 | Appearance |  | dropped: navigation row; the new sections link directly |
| 8 | Dot | `barConfig.enabled (dot bar config)` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |

### `dankbar_settings` (General)

62 controls: 2 main, 18 advanced, 1 custom, 41 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Orientation | `barConfig.position` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 2 | Position (edge picker) | `barConfig.position` | main: desktop (bar:position) |
| 3 | Placement | `barConfig.islandFloating + barConfig.islandPlac...` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 4 | Style | `barConfig.islandNotch` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 5 | Edge margin | `barConfig.islandFreeEdgeMargin` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 6 | Outer gap | `barConfig.islandOuterGap` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 7 | Horizontal/Vertical offset | `barConfig.islandAlongOffset` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 8 | Reserved height/width | `barConfig.islandReserveThickness` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 9 | Display picker (SettingsDisplayPicker) | `barConfig.screenPreferences / showOnLastDisplay...` | custom: BarList @ desktop (which displays show the bar) |
| 10 | Auto-hide (+ delay slider) | `barConfig.autoHide / barConfig.autoHideDelay` | main: desktop (bar:autoHide, bar:autoHideDelay) |
| 11 | Strict auto-hide | `barConfig.autoHideStrict` | advanced: desktop/bar |
| 12 | Hide when windows open | `barConfig.showOnWindowsOpen` | advanced: desktop/bar |
| 13 | Show on overview | `barConfig.openOnOverview` | dropped: bar on the compositor overview; niri-only |
| 14 | Manual show/hide | `barConfig.visible` | advanced: desktop/bar (bar:visible) |
| 15 | Shared shortcuts | `barConfig.islandSharedRouting` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 16 | Launcher | `barConfig.islandRouteLauncher` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 17 | Control Center | `barConfig.islandRouteControlCenter` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 18 | Notification Center | `barConfig.islandRouteNotificationCenter` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 19 | Clipboard | `barConfig.islandRouteClipboard` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 20 | Power menu | `barConfig.islandRoutePowerMenu` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 21 | Dashboard | `barConfig.islandRouteDash` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 22 | Media | `barConfig.islandRouteMedia` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 23 | Weather | `barConfig.islandRouteWeather` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 24 | Wallpapers | `barConfig.islandRouteWallpaper` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 25 | Expansion mode | `barConfig.islandInteractionMode` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 26 | Open delay | `barConfig.islandHoverOpenDelay` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 27 | Hide delay | `barConfig.islandHoverCloseDelay` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 28 | Dashboard tabs | `barConfig.islandDashTabs` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 29 | Keep clock with media | `barConfig.islandMediaClockVisible` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 30 | Lyrics | `barConfig.islandMediaLyrics` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 31 | Switch to media when playback starts | `barConfig.islandMediaAutoSwitch` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 32 | Use standard popups | `barConfig.islandNotificationPopups` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 33 | Use standard OSDs | `barConfig.islandSystemOsd` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 34 | Charging | `barConfig.islandChargingPulse` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 35 | Expand by default | `barConfig.islandNotificationExpand` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 36 | Clear badge on open | `barConfig.islandNotificationBadgeClearOnOpen` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 37 | Surfaces | `SettingsData.frameMode` | advanced: desktop/advanced (frameMode) |
| 38 | Show on overview | `SettingsData.frameShowOnOverview` | dropped: frame on overview; niri-only |
| 39 | Expose the arcs | `SettingsData.frameCloseGaps` | dropped: connected-frame launcher fine-tuning; niche |
| 40 | Launcher emerge side | `SettingsData.frameLauncherEmergeSide` | dropped: connected-frame launcher fine-tuning; niche |
| 41 | Arc extender | `SettingsData.frameLauncherArcExtender` | dropped: connected-frame launcher fine-tuning; niche |
| 42 | Edge hover reveal | `SettingsData.frameLauncherEdgeHover` | dropped: connected-frame launcher fine-tuning; niche |
| 43 | Frame displays (SettingsDisplayPicker) | `SettingsData.frameScreenPreferences` | dropped: per-display frame picker; niche |
| 44 | Hover popouts | `barConfig.hoverPopouts` | advanced: desktop/bar |
| 45 | Open delay | `barConfig.hoverPopoutDelay` | advanced: desktop/bar |
| 46 | Scroll wheel | `barConfig.scrollEnabled` | advanced: desktop/bar |
| 47 | Y axis | `barConfig.scrollYBehavior` | advanced: desktop/bar |
| 48 | X axis | `barConfig.scrollXBehavior` | advanced: desktop/bar |
| 49 | Follow mouse | `barConfig.clickActionFollowMouse` | advanced: desktop/bar |
| 50 | Middle click | `barConfig.middleClickAction` | advanced: desktop/bar |
| 51 | Right click | `barConfig.rightClickAction` | advanced: desktop/bar |
| 52 | Click through | `barConfig.clickThrough` | advanced: desktop/bar |
| 53 | Use overlay layer | `barConfig.useOverlayLayer` | advanced: desktop/bar |
| 54 | Hide bar on fullscreen | `barConfig.hideOnFullscreen` | dropped: niri-only |
| 55 | Use overlay layer (island) | `barConfig.islandUseOverlayLayer` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 56 | Maximize detection | `barConfig.maximizeDetection` | advanced: desktop/bar |
| 57 | Exclusive zone offset | `barConfig.bottomGap` | advanced: desktop/bar |
| 58 | Auto popup gaps | `barConfig.popupGapsAuto` | advanced: desktop/bar |
| 59 | Gap size | `barConfig.popupGapsManual` | advanced: desktop/bar |
| 60 | Spring stiffness | `barConfig.islandSpringStiffness` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 61 | Spring damping | `barConfig.islandSpringDamping` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 62 | Spring mass | `barConfig.islandSpringMass` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |

### `dankbar_appearance` (Appearance)

54 controls: 3 main, 30 advanced, 0 custom, 21 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Radius | `SettingsData.frameRounding` | advanced: desktop/advanced (frameRounding) |
| 2 | Thickness | `SettingsData.frameThickness` | advanced: desktop/advanced (frameThickness) |
| 3 | Bar size | `SettingsData.frameBarSize` | advanced: desktop/advanced (frameBarSize) |
| 4 | Bar inset padding | `SettingsData.frameBarInsetPadding` | dropped: frame bar inset; niche |
| 5 | Blur | `SettingsData.frameBlurEnabled` | advanced: desktop/advanced (frameBlurEnabled) |
| 6 | Background | `frameBarConfig.surfaceColor / surfaceCustomColor` | dropped: frame bar colour; niche |
| 7 | Opacity (Override) | `frameBarConfig.followInterfaceStyle / transparency` | dropped: frame opacity override; niche |
| 8 | Palette | `barConfig.islandPalette` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 9 | High contrast | `barConfig.islandHighContrast` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 10 | Background | `barConfig.surfaceColor / barConfig.surfaceCusto...` | advanced: desktop/bar (bar:surfaceColor, bar:surfaceCustomColor) |
| 11 | Corner style | `barConfig.squareCorners + barConfig.attachToScr...` | advanced: desktop/bar (bar:squareCorners, bar:attachToScreenEdge as two switches) |
| 12 | Goth corners | `barConfig.gothCornersEnabled` | advanced: desktop/bar |
| 13 | Custom radius | `barConfig.gothCornerRadiusOverride / gothCorner...` | advanced: desktop/bar (bar:gothCornerRadiusOverride, bar:gothCornerRadiusValue) |
| 14 | Border | `barConfig.borderEnabled` | advanced: desktop/bar |
| 15 | Color | `barConfig.borderColor` | advanced: desktop/bar |
| 16 | Opacity | `barConfig.borderOpacity` | advanced: desktop/bar |
| 17 | Thickness | `barConfig.borderThickness` | advanced: desktop/bar |
| 18 | Height/Width (island compact thickness) | `barConfig.islandCompactThickness` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 19 | Size | `barConfig.innerPadding` | advanced: desktop/bar (bar:innerPadding) |
| 20 | Font scale | `barConfig.fontScale` | main: desktop (bar:fontScale) |
| 21 | Icon scale | `barConfig.iconScale` | main: desktop (bar:iconScale) |
| 22 | Edge spacing | `barConfig.spacing` | advanced: desktop/bar |
| 23 | Width/Height (length mode) | `barConfig.barLengthMode` | advanced: desktop/bar |
| 24 | Percentage | `barConfig.barLengthPercent` | advanced: desktop/bar |
| 25 | Length padding | `barConfig.barLengthPadding` | advanced: desktop/bar |
| 26 | Inset padding | `barConfig.barInsetPadding (or SettingsData.barI...` | advanced: desktop/bar (off = -1) |
| 27 | Sync inset padding | `SettingsData.barInsetPaddingSyncAll` | dropped: sync inset padding across bars; niche |
| 28 | Layout |  | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 29 | Clock style | `barConfig.islandHomeClockDisplay` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 30 | Volume style | `barConfig.islandHomeVolumeDisplay` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 31 | Brightness style | `barConfig.islandHomeBrightnessDisplay` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 32 | Status | `barConfig.islandHomeStatusContent / barConfig.i...` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 33 | Color | `barConfig.batteryColorMode` | dropped: island-card copy of the battery colour (kept from bar_widget#102 in desktop/bar) |
| 34 | Size | `barConfig.islandHomeCompactTight` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 35 | Show | `barConfig.islandSatellitesEnabled` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 36 | Position | `barConfig.islandSatellitePosition` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 37 | Background | `barConfig.islandSatelliteBackground` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 38 | Goth corners | `barConfig.islandSatelliteGothCorners` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 39 | Custom radius | `barConfig.gothCornerRadiusOverride / gothCorner...` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 40 | Override opacity | `barConfig.islandSatelliteFollowInterfaceStyle /...` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 41 | Gap | `barConfig.islandSatelliteGap` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 42 | Widget style | `barConfig.widgetStyle` | main: desktop (bar:widgetStyle) |
| 43 | Background | `barConfig.noBackground` | advanced: desktop/bar |
| 44 | Override opacity | `barConfig.widgetFollowInterfaceStyle / widgetTr...` | advanced: desktop/bar (bar:widgetFollowInterfaceStyle, bar:widgetTransparency) |
| 45 | Padding | `barConfig.widgetPadding` | advanced: desktop/bar |
| 46 | Maximize widget icons | `barConfig.maximizeWidgetIcons` | advanced: desktop/bar |
| 47 | Maximize widget text | `barConfig.maximizeWidgetText` | advanced: desktop/bar |
| 48 | Widget outline | `barConfig.widgetOutlineEnabled` | advanced: desktop/bar |
| 49 | Color | `barConfig.widgetOutlineColor` | advanced: desktop/bar |
| 50 | Opacity | `barConfig.widgetOutlineOpacity` | advanced: desktop/bar |
| 51 | Thickness | `barConfig.widgetOutlineThickness` | advanced: desktop/bar |
| 52 | Text style | `SettingsData.widgetColorMode` | advanced: desktop/bar (widgetColorMode, all bars) |
| 53 | Background | `SettingsData.widgetBackgroundColor / widgetBack...` | advanced: desktop/bar (widgetBackgroundColor, widgetBackgroundCustomColor) |
| 54 | Custom blend | `SettingsData.widgetBackgroundCustomStrength` | advanced: desktop/bar |

### `dankbar_dot` (Dot)

34 controls: 0 main, 0 advanced, 0 custom, 34 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Size | `barConfig.islandFreeSize` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 2 | Icon | `barConfig.islandFreeIconMode` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 3 | Symbol (icon picker) | `barConfig.islandFreeIcon` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 4 | Custom (image path + file browser) | `barConfig.islandFreeIconPath` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 5 | Color override | `barConfig.islandFreeIconColor` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 6 | Edge margin | `barConfig.islandFreeEdgeMargin` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 7 | Idle delay | `barConfig.islandFreeIdleDelay` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 8 | Idle size | `barConfig.islandFreeIdleScale` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 9 | Idle opacity | `barConfig.islandFreeIdleOpacity` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 10 | Reset Position | `SessionData.islandFreePositions` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 11 | Background | `barConfig.surfaceColor / surfaceCustomColor` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 12 | Opacity | `barConfig.transparency` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 13 | Palette | `barConfig.islandPalette` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 14 | High contrast | `barConfig.islandHighContrast` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 15 | Display picker | `barConfig.screenPreferences / showOnLastDisplay` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 16 | Shared shortcuts | `barConfig.islandSharedRouting` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 17 | Launcher | `barConfig.islandRouteLauncher` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 18 | Control Center | `barConfig.islandRouteControlCenter` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 19 | Notification Center | `barConfig.islandRouteNotificationCenter` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 20 | Clipboard | `barConfig.islandRouteClipboard` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 21 | Power menu | `barConfig.islandRoutePowerMenu` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 22 | Dashboard | `barConfig.islandRouteDash` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 23 | Media | `barConfig.islandRouteMedia` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 24 | Weather | `barConfig.islandRouteWeather` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 25 | Wallpapers | `barConfig.islandRouteWallpaper` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 26 | Dashboard tabs | `barConfig.islandDashTabs` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 27 | Use standard popups | `barConfig.islandNotificationPopups` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 28 | Use standard OSDs | `barConfig.islandSystemOsd` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 29 | Charging | `barConfig.islandChargingPulse` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 30 | Expand by default | `barConfig.islandNotificationExpand` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 31 | Clear badge on open | `barConfig.islandNotificationBadgeClearOnOpen` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 32 | Spring stiffness | `barConfig.islandSpringStiffness` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 33 | Spring damping | `barConfig.islandSpringDamping` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 34 | Spring mass | `barConfig.islandSpringMass` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |

### `dankbar_widgets` (Bar widgets)

11 controls: 0 main, 0 advanced, 8 custom, 3 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Bar selector | `SettingsUiState.selectedBarId` | custom: BarWidgets @ desktop (follows the BarList selection) |
| 2 | Reset | `barConfig.leftWidgets/centerWidgets/rightWidgets` | custom: BarWidgets @ desktop |
| 3 | Left/Top section | `barConfig.leftWidgets` | custom: BarWidgets @ desktop |
| 4 | Center/Middle section | `barConfig.centerWidgets` | custom: BarWidgets @ desktop |
| 5 | Right/Bottom section | `barConfig.rightWidgets` | custom: BarWidgets @ desktop |
| 6 | Center: index / geometric centering buttons | `SettingsData.centeringMode` | custom: BarWidgets @ desktop |
| 7 | Section overflow: Auto overflow | `barConfig.<section>OverflowMode` | custom: BarWidgets @ desktop |
| 8 | Section overflow: Overflow button position | `barConfig.<section>OverflowPosition` | custom: BarWidgets @ desktop |
| 9 | Home layout editor (IslandHomeLayoutEditor) | `barConfig.islandHomeLayout (via SettingsData.ge...` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 10 | Launcher |  | dropped: navigation row; the new sections link directly |
| 11 | Time & weather |  | dropped: navigation row; the new sections link directly |

### `bar_widget` (Widget settings (title from SettingsUiState.selectedWidgetTitle))

151 controls: 0 main, 1 advanced, 110 custom, 40 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Weather |  | dropped: navigation row; the new sections link directly |
| 2 | Show in bar / Show in dock | `barWidget.enabled` | custom: BarWidgets @ desktop (per-widget options) |
| 3 | Placement | `barWidget.overflowMode` | custom: BarWidgets @ desktop (per-widget options) |
| 4 | Overflow priority | `barWidget.overflowPriority` | custom: BarWidgets @ desktop (per-widget options) |
| 5 | Background | `barWidget.background` | custom: BarWidgets @ desktop (per-widget options) |
| 6 | Icon | `barWidget.launcherLogoMode` | custom: BarWidgets @ desktop (per-widget options) |
| 7 | Custom (path + file browser) | `barWidget.launcherLogoCustomPath` | custom: BarWidgets @ desktop (per-widget options) |
| 8 | Color override | `barWidget.launcherLogoColorOverride` | custom: BarWidgets @ desktop (per-widget options) |
| 9 | Size offset | `barWidget.launcherLogoSizeOffset` | custom: BarWidgets @ desktop (per-widget options) |
| 10 | Brightness | `barWidget.launcherLogoBrightness` | custom: BarWidgets @ desktop (per-widget options) |
| 11 | Contrast | `barWidget.launcherLogoContrast` | custom: BarWidgets @ desktop (per-widget options) |
| 12 | Style | `barWidget.workspaceIndicatorStyle` | custom: BarWidgets @ desktop (per-widget options) |
| 13 | Compact | `barWidget.workspaceIndicatorCompact` | custom: BarWidgets @ desktop (per-widget options) |
| 14 | Roundness (Override) | `barWidget.workspaceIndicatorRoundness` | custom: BarWidgets @ desktop (per-widget options) |
| 15 | Index numbers | `barWidget.showWorkspaceIndex` | custom: BarWidgets @ desktop (per-widget options) |
| 16 | Names | `barWidget.showWorkspaceName` | custom: BarWidgets @ desktop (per-widget options) |
| 17 | Show apps | `barWidget.showWorkspaceApps` | custom: BarWidgets @ desktop (per-widget options) |
| 18 | Max apps to show | `barWidget.maxWorkspaceIcons` | custom: BarWidgets @ desktop (per-widget options) |
| 19 | Icon size | `barWidget.workspaceAppIconSizeOffset` | custom: BarWidgets @ desktop (per-widget options) |
| 20 | Show occupied only | `barWidget.showOccupiedWorkspacesOnly` | custom: BarWidgets @ desktop (per-widget options) |
| 21 | Show scratchpads | `barWidget.showSpecialWorkspaces` | custom: BarWidgets @ desktop (per-widget options) |
| 22 | Focused color | `barWidget.workspaceColorMode` | custom: BarWidgets @ desktop (per-widget options) |
| 23 | Occupied color | `barWidget.workspaceOccupiedColorMode` | custom: BarWidgets @ desktop (per-widget options) |
| 24 | Unfocused color | `barWidget.workspaceUnfocusedColorMode` | custom: BarWidgets @ desktop (per-widget options) |
| 25 | Urgent color | `barWidget.workspaceUrgentColorMode` | custom: BarWidgets @ desktop (per-widget options) |
| 26 | Focused border | `barWidget.workspaceFocusedBorderEnabled` | custom: BarWidgets @ desktop (per-widget options) |
| 27 | Border color | `barWidget.workspaceFocusedBorderColor` | custom: BarWidgets @ desktop (per-widget options) |
| 28 | Border thickness | `barWidget.workspaceFocusedBorderThickness` | custom: BarWidgets @ desktop (per-widget options) |
| 29 | Separate appearance (unfocused displays tab) | `barWidget.workspaceUnfocusedMonitorSeparateAppe...` | custom: BarWidgets @ desktop (per-widget options) |
| 30 | Unfocused-display colors (focused/occupied/unfocused/urgent + custom) | `barWidget.workspaceUnfocusedMonitorColorMode / ...` | custom: BarWidgets @ desktop (per-widget options) |
| 31 | Unfocused-display border (enabled/color/custom/thickness) | `barWidget.workspaceUnfocusedMonitorBorderEnable...` | custom: BarWidgets @ desktop (per-widget options) |
| 32 | Icons (per named workspace / scratchpad icon picker) | `SettingsData.workspaceNameIcons` | custom: BarWidgets @ desktop (per-widget options) |
| 33 | Minimum workspaces | `barWidget.showWorkspacePadding / workspacePaddi...` | custom: BarWidgets @ desktop (per-widget options) |
| 34 | Group apps | `barWidget.groupWorkspaceApps` | custom: BarWidgets @ desktop (per-widget options) |
| 35 | Group on active workspace | `barWidget.groupActiveWorkspaceApps` | custom: BarWidgets @ desktop (per-widget options) |
| 36 | Highlight focused app | `barWidget.workspaceActiveAppHighlightEnabled` | custom: BarWidgets @ desktop (per-widget options) |
| 37 | Don't dim unfocused apps | `barWidget.workspaceUnfocusedAppsFullOpacity` | custom: BarWidgets @ desktop (per-widget options) |
| 38 | Follow display focus | `barWidget.workspaceFollowFocus` | custom: BarWidgets @ desktop (per-widget options) |
| 39 | Move workspace to this display | `barWidget.workspaceMoveToOutput` | custom: BarWidgets @ desktop (per-widget options) |
| 40 | Reverse scroll direction | `barWidget.reverseScrolling` | custom: BarWidgets @ desktop (per-widget options) |
| 41 | Drag to reorder | `barWidget.workspaceDragReorder` | custom: BarWidgets @ desktop (per-widget options) |
| 42 | Show all tags | `barWidget.dwlShowAllTags` | custom: BarWidgets @ desktop (per-widget options) |
| 43 | Compact mode | `barWidget.clockCompactMode` | custom: BarWidgets @ desktop (per-widget options) |
| 44 | Order | `barWidget.clockDateOrder` | custom: BarWidgets @ desktop (per-widget options) |
| 45 | Notification badge | `barWidget.clockNotificationBadge` | custom: BarWidgets @ desktop (per-widget options) |
| 46 | Click action | `barWidget.clockClickAction` | custom: BarWidgets @ desktop (per-widget options) |
| 47 | Custom command | `barWidget.clockClickCommand` | custom: BarWidgets @ desktop (per-widget options) |
| 48 | Time & weather |  | dropped: navigation row; the new sections link directly |
| 49 | Style | `barWidget.mediaStyle` | custom: BarWidgets @ desktop (per-widget options) |
| 50 | Size | `barWidget.mediaSize` | custom: BarWidgets @ desktop (per-widget options) |
| 51 | Adaptive width | `barWidget.mediaAdaptiveWidthEnabled` | custom: BarWidgets @ desktop (per-widget options) |
| 52 | Lyrics | `barWidget.mediaShowLyrics` | custom: BarWidgets @ desktop (per-widget options) |
| 53 | Smooth lyrics highlight | `barWidget.mediaSmoothLyrics` | custom: BarWidgets @ desktop (per-widget options) |
| 54 | Cover art | `barWidget.mediaShowCoverArt` | custom: BarWidgets @ desktop (per-widget options) |
| 55 | Scroll wheel | `barWidget.audioScrollMode` | custom: BarWidgets @ desktop (per-widget options) |
| 56 | Media player |  | dropped: navigation row; the new sections link directly |
| 57 | Compact mode | `barWidget.focusedWindowCompactMode` | custom: BarWidgets @ desktop (per-widget options) |
| 58 | Show icon | `barWidget.focusedWindowShowIcon` | custom: BarWidgets @ desktop (per-widget options) |
| 59 | Size | `barWidget.focusedWindowSize` | custom: BarWidgets @ desktop (per-widget options) |
| 60 | Compact mode | `barWidget.runningAppsCompactMode` | custom: BarWidgets @ desktop (per-widget options) |
| 61 | Group by app | `barWidget.runningAppsGroupByApp` | custom: BarWidgets @ desktop (per-widget options) |
| 62 | Current workspace | `barWidget.runningAppsCurrentWorkspace` | custom: BarWidgets @ desktop (per-widget options) |
| 63 | Current display | `barWidget.runningAppsCurrentMonitor` | custom: BarWidgets @ desktop (per-widget options) |
| 64 | Compact mode | `barWidget.runningAppsCompactMode` | custom: BarWidgets @ desktop (per-widget options) |
| 65 | Current workspace | `barWidget.runningAppsCurrentWorkspace` | custom: BarWidgets @ desktop (per-widget options) |
| 66 | Group by app | `dockConfig.groupByApp` | dropped: the dock is hidden in Archelon |
| 67 | Separate pinned and running apps | `dockConfig.separatePinnedAndRunningApps` | dropped: the dock is hidden in Archelon |
| 68 | Max pinned apps | `barWidget.barMaxVisibleApps (dock: dockConfig.m...` | custom: BarWidgets @ desktop (per-widget options) |
| 69 | Max running apps | `barWidget.barMaxVisibleRunningApps (dock: dockC...` | custom: BarWidgets @ desktop (per-widget options) |
| 70 | Show badge | `barWidget.barShowOverflowBadge (dock: dockConfi...` | custom: BarWidgets @ desktop (per-widget options) |
| 71 | Launcher button: Show | `barWidget.launcherEnabled` | custom: BarWidgets @ desktop (per-widget options) |
| 72 | Launcher button: Icon | `barWidget.launcherLogoMode` | custom: BarWidgets @ desktop (per-widget options) |
| 73 | Launcher button: Custom path | `barWidget.launcherLogoCustomPath` | custom: BarWidgets @ desktop (per-widget options) |
| 74 | Launcher button: Color override | `barWidget.launcherLogoColorOverride` | custom: BarWidgets @ desktop (per-widget options) |
| 75 | Launcher button: Size offset | `barWidget.launcherLogoSizeOffset` | custom: BarWidgets @ desktop (per-widget options) |
| 76 | Launcher button: Brightness | `barWidget.launcherLogoBrightness` | custom: BarWidgets @ desktop (per-widget options) |
| 77 | Launcher button: Contrast | `barWidget.launcherLogoContrast` | custom: BarWidgets @ desktop (per-widget options) |
| 78 | Trash: Show | `dockConfig.showTrash` | dropped: the dock is hidden in Archelon |
| 79 | Trash: Open with | `dockConfig.trashFileManager` | dropped: the dock is hidden in Archelon |
| 80 | Trash: Custom command | `dockConfig.trashCustomCommand` | dropped: the dock is hidden in Archelon |
| 81 | Indicators | `barWidget.appsDockHideIndicators` | custom: BarWidgets @ desktop (per-widget options) |
| 82 | Colorize active | `barWidget.appsDockColorizeActive` | custom: BarWidgets @ desktop (per-widget options) |
| 83 | Active color | `barWidget.appsDockActiveColorMode` | custom: BarWidgets @ desktop (per-widget options) |
| 84 | Magnification | `barWidget.appsDockEnlargeOnHover / appsDockEnla...` | custom: BarWidgets @ desktop (per-widget options) |
| 85 | Icon size | `barWidget.appsDockIconSizePercentage` | custom: BarWidgets @ desktop (per-widget options) |
| 86 | Spacing | `barWidget.appsDockSpacing` | custom: BarWidgets @ desktop (per-widget options) |
| 87 | Use inline expansion | `barWidget.trayUseInlineExpansion` | custom: BarWidgets @ desktop (per-widget options) |
| 88 | Single-line popup | `barWidget.trayPopupSingleLine` | custom: BarWidgets @ desktop (per-widget options) |
| 89 | Auto overflow | `barWidget.trayAutoOverflow` | custom: BarWidgets @ desktop (per-widget options) |
| 90 | Max visible | `barWidget.trayMaxVisibleItems` | custom: BarWidgets @ desktop (per-widget options) |
| 91 | Icon spacing | `barWidget.trayIconSpacing` | custom: BarWidgets @ desktop (per-widget options) |
| 92 | Tray icon tint (global) | `SettingsData.systemTrayIconTintMode` | custom: BarWidgets @ desktop (per-widget options) |
| 93 | Tint saturation (global) | `SettingsData.systemTrayIconTintSaturation` | custom: BarWidgets @ desktop (per-widget options) |
| 94 | Tint strength (global) | `SettingsData.systemTrayIconTintStrength` | custom: BarWidgets @ desktop (per-widget options) |
| 95 | Show percentage | `barWidget.showBatteryPercent` | custom: BarWidgets @ desktop (per-widget options) |
| 96 | Only on battery (percent) | `barWidget.showBatteryPercentOnlyOnBattery` | custom: BarWidgets @ desktop (per-widget options) |
| 97 | Show remaining time | `barWidget.showBatteryTime` | custom: BarWidgets @ desktop (per-widget options) |
| 98 | Only on battery (time) | `barWidget.showBatteryTimeOnlyOnBattery` | custom: BarWidgets @ desktop (per-widget options) |
| 99 | Show charge rate | `barWidget.showBatteryPowerCharging` | custom: BarWidgets @ desktop (per-widget options) |
| 100 | Show discharge rate | `barWidget.showBatteryPowerDischarging` | custom: BarWidgets @ desktop (per-widget options) |
| 101 | Battery style | `barWidget.batteryStyle` | custom: BarWidgets @ desktop (per-widget options) |
| 102 | Battery (color mode, per bar) | `barConfig.batteryColorMode` | advanced: desktop/bar (bar:batteryColorMode) |
| 103 | Indicators (reorderable toggle list) | `barWidget.controlCenterGroupOrder + barWidget.s...` | custom: BarWidgets @ desktop (per-widget options) |
| 104 | Microphone | `barWidget.privacyShowMicIcon` | custom: BarWidgets @ desktop (per-widget options) |
| 105 | Camera | `barWidget.privacyShowCameraIcon` | custom: BarWidgets @ desktop (per-widget options) |
| 106 | Screen sharing | `barWidget.privacyShowScreenShareIcon` | custom: BarWidgets @ desktop (per-widget options) |
| 107 | Compact mode | `barWidget.keyboardLayoutNameCompactMode` | custom: BarWidgets @ desktop (per-widget options) |
| 108 | Show icon | `barWidget.keyboardLayoutNameShowIcon` | custom: BarWidgets @ desktop (per-widget options) |
| 109 | Label overrides (raw -> label add/remove list) | `barWidget.keyboardLayoutNameLabelOverrides` | custom: BarWidgets @ desktop (per-widget options) |
| 110 | Force padding | `barWidget.minimumWidth` | custom: BarWidgets @ desktop (per-widget options) |
| 111 | Show swap | `barWidget.showSwap` | custom: BarWidgets @ desktop (per-widget options) |
| 112 | Show in GB | `barWidget.showInGb` | custom: BarWidgets @ desktop (per-widget options) |
| 113 | GPU | `barWidget.selectedGpuIndex + barWidget.pciId` | custom: BarWidgets @ desktop (per-widget options) |
| 114 | Mount | `barWidget.mountPath` | custom: BarWidgets @ desktop (per-widget options) |
| 115 | Show mount path | `barWidget.showMountPath` | custom: BarWidgets @ desktop (per-widget options) |
| 116 | Disk usage format | `barWidget.diskUsageMode` | custom: BarWidgets @ desktop (per-widget options) |
| 117 | Hide when idle | `barWidget.hideWhenIdle` | custom: BarWidgets @ desktop (per-widget options) |
| 118 | Compact mode | `barWidget.compactMode` | custom: BarWidgets @ desktop (per-widget options) |
| 119 | Hide when no updates | `barWidget.hideWhenIdle` | custom: BarWidgets @ desktop (per-widget options) |
| 120 | Software updates |  | dropped: navigation row; the new sections link directly |
| 121 | Layout (inline IslandHomeLayoutEditor) | `barConfig.islandHomeLayout` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 122 | Clock style | `barConfig.islandHomeClockDisplay` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 123 | Volume style | `barConfig.islandHomeVolumeDisplay` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 124 | Brightness style | `barConfig.islandHomeBrightnessDisplay` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 125 | Status | `barConfig.islandHomeStatusContent / barConfig.i...` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 126 | Size | `barConfig.islandHomeCompactTight` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 127 | Background | `barConfig.islandWidgetBackground` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 128 | Launcher | `barConfig.islandRouteLauncher` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 129 | Control Center | `barConfig.islandRouteControlCenter` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 130 | Notification Center | `barConfig.islandRouteNotificationCenter` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 131 | Clipboard | `barConfig.islandRouteClipboard` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 132 | Power menu | `barConfig.islandRoutePowerMenu` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 133 | Dashboard | `barConfig.islandRouteDash` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 134 | Media | `barConfig.islandRouteMedia` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 135 | Weather | `barConfig.islandRouteWeather` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 136 | Wallpapers | `barConfig.islandRouteWallpaper` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 137 | Expansion mode | `barConfig.islandInteractionMode` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 138 | Open delay | `barConfig.islandHoverOpenDelay` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 139 | Hide delay | `barConfig.islandHoverCloseDelay` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 140 | Dashboard tabs | `barConfig.islandDashTabs` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 141 | Keep clock with media | `barConfig.islandMediaClockVisible` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 142 | Lyrics | `barConfig.islandMediaLyrics` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 143 | Switch to media when playback starts | `barConfig.islandMediaAutoSwitch` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 144 | Use standard popups | `barConfig.islandNotificationPopups` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 145 | Use standard OSDs | `barConfig.islandSystemOsd` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 146 | Charging | `barConfig.islandChargingPulse` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 147 | Expand by default | `barConfig.islandNotificationExpand` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 148 | Clear badge on open | `barConfig.islandNotificationBadgeClearOnOpen` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 149 | Spring stiffness | `barConfig.islandSpringStiffness` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 150 | Spring damping | `barConfig.islandSpringDamping` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |
| 151 | Spring mass | `barConfig.islandSpringMass` | dropped: Dynamic Island / Dot bar layouts are not part of Archelon's desktop (standard bar only) |

### `dock` (Dock)

6 controls: 0 main, 0 advanced, 0 custom, 6 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Add | `SettingsData.dockConfigs` | dropped: the dock is hidden in Archelon |
| 2 | <dock name> (instance row: select / enable toggle / delete) | `SettingsData.dockConfigs` | dropped: the dock is hidden in Archelon |
| 3 | Name | `dockConfig.name` | dropped: the dock is hidden in Archelon |
| 4 | Layout | `dockConfig.position` | dropped: the dock is hidden in Archelon |
| 5 | General / Apps & widgets / Appearance (nav rows) |  | dropped: the dock is hidden in Archelon |
| 6 | Advanced |  | dropped: the dock is hidden in Archelon |

### `dock_general` (General)

8 controls: 0 main, 0 advanced, 0 custom, 8 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Displays (display picker) | `dockConfig.screenPreferences` | dropped: the dock is hidden in Archelon |
| 2 | Show on last display | `dockConfig.showOnLastDisplay` | dropped: the dock is hidden in Archelon |
| 3 | Style | `dockConfig.mode` | dropped: the dock is hidden in Archelon |
| 4 | Alignment | `dockConfig.taskbarAlign` | dropped: the dock is hidden in Archelon |
| 5 | Auto-hide | `dockConfig.autoHide` | dropped: the dock is hidden in Archelon |
| 6 | Smart auto-hide | `dockConfig.smartAutoHide` | dropped: the dock is hidden in Archelon |
| 7 | Middle-click action | `dockConfig.middleClickAction` | dropped: the dock is hidden in Archelon |
| 8 | Right-click empty space to edit | `dockConfig.editOnRightClick` | dropped: the dock is hidden in Archelon |

### `dock_widgets` (Apps & widgets)

20 controls: 0 main, 0 advanced, 0 custom, 20 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Open widgets | `dockConfig.widgetExpansion` | dropped: the dock is hidden in Archelon |
| 2 | Dock widget list (drag reorder) | `dockConfig.widgets / dockConfig.order` | dropped: the dock is hidden in Archelon |
| 3 | Size (spacer widget) | `dockConfig.widgets[i].size` | dropped: the dock is hidden in Archelon |
| 4 | Current workspace | `dockAppsWidget.runningAppsCurrentWorkspace` | dropped: the dock is hidden in Archelon |
| 5 | Group by app | `dockConfig.groupByApp` | dropped: the dock is hidden in Archelon |
| 6 | Separate pinned and running apps | `dockConfig.separatePinnedAndRunningApps` | dropped: the dock is hidden in Archelon |
| 7 | Max pinned apps | `dockConfig.maxVisibleApps` | dropped: the dock is hidden in Archelon |
| 8 | Max running apps | `dockConfig.maxVisibleRunningApps` | dropped: the dock is hidden in Archelon |
| 9 | Show badge | `dockConfig.showOverflowBadge` | dropped: the dock is hidden in Archelon |
| 10 | Show | `dockConfig.launcherEnabled` | dropped: the dock is hidden in Archelon |
| 11 | Icon | `dockConfig.launcherLogoMode` | dropped: the dock is hidden in Archelon |
| 12 | Custom | `dockConfig.launcherLogoCustomPath` | dropped: the dock is hidden in Archelon |
| 13 | Color override | `dockConfig.launcherLogoColorOverride` | dropped: the dock is hidden in Archelon |
| 14 | Size offset | `dockConfig.launcherLogoSizeOffset` | dropped: the dock is hidden in Archelon |
| 15 | Brightness | `dockConfig.launcherLogoBrightness` | dropped: the dock is hidden in Archelon |
| 16 | Contrast | `dockConfig.launcherLogoContrast` | dropped: the dock is hidden in Archelon |
| 17 | Show | `dockConfig.showTrash` | dropped: the dock is hidden in Archelon |
| 18 | Open with | `dockConfig.trashFileManager` | dropped: the dock is hidden in Archelon |
| 19 | Custom command | `dockConfig.trashCustomCommand` | dropped: the dock is hidden in Archelon |
| 20 | Add widget | `dockConfig.widgets` | dropped: the dock is hidden in Archelon |

### `dock_appearance` (Appearance)

18 controls: 0 main, 0 advanced, 0 custom, 18 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Icon size | `dockConfig.iconSize` | dropped: the dock is hidden in Archelon |
| 2 | Spacing | `dockConfig.itemSpacing` | dropped: the dock is hidden in Archelon |
| 3 | Padding | `dockConfig.spacing` | dropped: the dock is hidden in Archelon |
| 4 | Margin | `dockConfig.margin` | dropped: the dock is hidden in Archelon |
| 5 | Magnification | `dockConfig.magnification` | dropped: the dock is hidden in Archelon |
| 6 | Scale | `dockConfig.magnificationScale` | dropped: the dock is hidden in Archelon |
| 7 | Animation style | `dockConfig.magnificationProfile` | dropped: the dock is hidden in Archelon |
| 8 | Push neighboring icons | `dockConfig.magnificationExpand` | dropped: the dock is hidden in Archelon |
| 9 | Indicators | `dockAppsWidget.appsDockHideIndicators (inverted)` | dropped: the dock is hidden in Archelon |
| 10 | Indicator style | `dockConfig.indicatorStyle` | dropped: the dock is hidden in Archelon |
| 11 | Colorize active | `dockAppsWidget.appsDockColorizeActive` | dropped: the dock is hidden in Archelon |
| 12 | Active color | `dockAppsWidget.appsDockActiveColorMode` | dropped: the dock is hidden in Archelon |
| 13 | Border | `dockConfig.borderEnabled` | dropped: the dock is hidden in Archelon |
| 14 | Color | `dockConfig.borderColor` | dropped: the dock is hidden in Archelon |
| 15 | Opacity | `dockConfig.borderOpacity` | dropped: the dock is hidden in Archelon |
| 16 | Thickness | `dockConfig.borderThickness` | dropped: the dock is hidden in Archelon |
| 17 | Opacity (controlled by Interface style) |  | dropped: the dock is hidden in Archelon |
| 18 | Dock margin, opacity, and border (Managed by Frame in Connected Mode) |  | dropped: the dock is hidden in Archelon |

### `dock_advanced` (Advanced)

6 controls: 0 main, 0 advanced, 0 custom, 6 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Use overlay layer | `dockConfig.useOverlayLayer` | dropped: the dock is hidden in Archelon |
| 2 | Over fullscreen | `dockConfig.showOnFullscreen` | dropped: the dock is hidden in Archelon |
| 3 | Show on overview | `dockConfig.openOnOverview` | dropped: the dock is hidden in Archelon |
| 4 | Exclusive zone offset | `dockConfig.bottomGap` | dropped: the dock is hidden in Archelon |
| 5 | Isolate displays | `dockConfig.isolateDisplays` | dropped: the dock is hidden in Archelon |
| 6 | Restore special workspace | `dockConfig.restoreSpecialWorkspaceOnClick` | dropped: the dock is hidden in Archelon |

### `launcher` (Launcher)

37 controls: 8 main, 14 advanced, 9 custom, 6 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Opens | `SettingsData.launcherStyle` | main: beacon (launcherStyle; "island" option dropped) |
| 2 | Shortcut |  | custom: Shortcuts @ input |
| 3 | Overlay | `SettingsData.niriOverviewOverlayEnabled` | dropped: niri-only |
| 4 | Opens | `SettingsData.niriOverviewLauncherStyle` | dropped: niri-only |
| 5 | Size | `SettingsData.dankLauncherV2Size` | main: beacon |
| 6 | Grid columns | `SettingsData.appLauncherGridColumns` | main: beacon |
| 7 | Show footer | `SettingsData.dankLauncherV2ShowFooter` | advanced: beacon/advanced |
| 8 | Show package source badges | `SettingsData.dankLauncherV2ShowSourceBadges` | advanced: beacon/advanced |
| 9 | Darken modal background (Disabled by Frame Mode link) |  | dropped: static note |
| 10 | Darken modal background | `SettingsData.modalDarkenBackground` | advanced: beacon/advanced (modalDarkenBackground) |
| 11 | Border (Managed by Frame in Connected Mode link) |  | dropped: static note |
| 12 | Border | `SettingsData.dankLauncherV2BorderEnabled` | advanced: beacon/advanced |
| 13 | Thickness | `SettingsData.dankLauncherV2BorderThickness` | advanced: beacon/advanced |
| 14 | Color | `SettingsData.dankLauncherV2BorderColor` | advanced: beacon/advanced |
| 15 | App actions | `SessionData.searchAppActions` | main: beacon (session:searchAppActions) |
| 16 | Remember last mode | `SettingsData.rememberLastMode` | advanced: beacon/advanced |
| 17 | History | `SettingsData.launcherHistoryEnabled` | main: beacon |
| 18 | Default action | `SettingsData.launcherEnterAction` | advanced: beacon/advanced |
| 19 | Remember last query | `SettingsData.rememberLastQuery` | advanced: beacon/advanced |
| 20 | Sort alphabetically | `SettingsData.sortAppsAlphabetically` | main: beacon |
| 21 | Include files in All tab | `SettingsData.dankLauncherV2IncludeFilesInAll` | main: beacon |
| 22 | Include folders in All tab | `SettingsData.dankLauncherV2IncludeFoldersInAll` | main: beacon |
| 23 | Next category / Previous category / All / Apps / Files / Plugins (o... | `SettingsData.launcherKeybinds` | dropped: launcher-internal tab keys; niche |
| 24 | <hidden app> Show | `SessionData.hiddenApps` | custom: LauncherHiddenApps @ beacon |
| 25 | <overridden app> Reset to default | `SessionData.appOverrides` | custom: LauncherHiddenApps @ beacon (app renames/overrides) |
| 26 | <built-in plugin name> (for each of dms_settings, dms_notepad, dms_... | `SettingsData.builtInPluginSettings[id].enabled` | custom: PluginList @ beacon |
| 27 | Launcher plugins (drag reorder + 'show in All without trigger' toggle) | `SettingsData.launcherPluginOrder (+ per-plugin ...` | custom: PluginList @ beacon |
| 28 | <built-in launcher plugin> Trigger | `SettingsData.builtInPluginSettings[id].trigger` | custom: PluginList @ beacon |
| 29 | <built-in launcher plugin> enabled | `SettingsData.builtInPluginSettings[id].enabled` | custom: PluginList @ beacon |
| 30 | Shortcut |  | custom: Shortcuts @ input |
| 31 | Show mode chips | `SettingsData.beaconShowModeChips` | advanced: beacon/advanced |
| 32 | Launch prefix | `SettingsData.launchPrefix` | advanced: beacon/advanced |
| 33 | Terminal | `SessionData.terminalOverride` | custom: DefaultApps @ apps (session:terminalOverride) |
| 34 | Clear All |  | advanced: beacon/advanced (call clearLauncherHistory) |
| 35 | <ranked app> remove | `AppUsageHistoryData.appUsageRanking` | dropped: remove one app from recents; niche (clear all kept) |
| 36 | Use overlay layer | `SettingsData.launcherUseOverlayLayer` | advanced: beacon/advanced |
| 37 | Unload on close | `SettingsData.dankLauncherV2UnloadOnClose` | advanced: beacon/advanced |

### `dank_dash` (Dashboard)

9 controls: 0 main, 2 advanced, 4 custom, 3 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Weather |  | dropped: navigation row; the new sections link directly |
| 2 | Media player |  | dropped: navigation row; the new sections link directly |
| 3 | Digital wellbeing |  | dropped: navigation row; the new sections link directly |
| 4 | Reset to default (header button) | `SettingsData.dashTabs` | custom: DashboardTabs @ desktop/advanced |
| 5 | Position | `SettingsData.dashTabPosition` | advanced: desktop/advanced (dashTabPosition) |
| 6 | Evenly space tabs | `SettingsData.dashTabsEvenlySpaced` | advanced: desktop/advanced |
| 7 | Tab list (drag reorder, enable toggle, edit) | `SettingsData.dashTabs` | custom: DashboardTabs @ desktop/advanced |
| 8 | DashOptionRow per spec (toggle/choice/number/slider/tone) | `SettingsData.dashOptions[entryId][spec.key]` | custom: DashboardTabs @ desktop/advanced (DashRegistry options) |
| 9 | Browse plugins |  | custom: PluginList @ beacon |

### `desktop_widgets` (Desktop widgets)

13 controls: 0 main, 1 advanced, 12 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Right-click menu | `SettingsData.desktopContextMenu` | advanced: desktop/advanced (desktopContextMenu) |
| 2 | Name + Add | `SettingsData.desktopWidgetGroups` | custom: DesktopWidgets @ desktop |
| 3 | <group> Rename | `SettingsData.desktopWidgetGroups` | custom: DesktopWidgets @ desktop |
| 4 | <group> Delete | `SettingsData.desktopWidgetGroups` | custom: DesktopWidgets @ desktop |
| 5 | Widget instance list (cross-group drag reorder) | `SettingsData.desktopWidgetInstances` | custom: DesktopWidgets @ desktop |
| 6 | <instance> enable toggle | `desktopWidgetInstance.enabled` | custom: DesktopWidgets @ desktop |
| 7 | <instance> Duplicate |  | custom: DesktopWidgets @ desktop |
| 8 | <instance> Delete |  | custom: DesktopWidgets @ desktop |
| 9 | <instance> configure (click) |  | custom: DesktopWidgets @ desktop |
| 10 | Reorder & group |  | custom: DesktopWidgets @ desktop |
| 11 | Browse plugins |  | custom: DesktopWidgets @ desktop |
| 12 | Edit widgets |  | custom: DesktopWidgets @ desktop |
| 13 | Add widget | `SettingsData.desktopWidgetInstances` | custom: DesktopWidgets @ desktop |

### `desktop_widget` (Widget settings (title from SettingsUiState.selectedWidgetTitle))

53 controls: 0 main, 0 advanced, 50 custom, 3 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | <widget name> enable | `desktopWidgetInstance.enabled` | custom: DesktopWidgets @ desktop (per-widget options) |
| 2 | Name | `desktopWidgetInstance.name` | custom: DesktopWidgets @ desktop (per-widget options) |
| 3 | Group | `desktopWidgetInstance.group` | custom: DesktopWidgets @ desktop (per-widget options) |
| 4 | Clock style | `desktopWidgetInstance.config.style` | custom: DesktopWidgets @ desktop (per-widget options) |
| 5 | Font | `desktopWidgetInstance.config.fontFamily` | custom: DesktopWidgets @ desktop (per-widget options) |
| 6 | Weight | `desktopWidgetInstance.config.weight` | custom: DesktopWidgets @ desktop (per-widget options) |
| 7 | Rounded | `desktopWidgetInstance.config.rounded` | custom: DesktopWidgets @ desktop (per-widget options) |
| 8 | Italic | `desktopWidgetInstance.config.italic` | custom: DesktopWidgets @ desktop (per-widget options) |
| 9 | Accent minutes | `desktopWidgetInstance.config.twoTone` | custom: DesktopWidgets @ desktop (per-widget options) |
| 10 | Show hour numbers | `desktopWidgetInstance.config.showAnalogNumbers` | custom: DesktopWidgets @ desktop (per-widget options) |
| 11 | Show seconds (analog) | `desktopWidgetInstance.config.showAnalogSeconds` | custom: DesktopWidgets @ desktop (per-widget options) |
| 12 | Show seconds (digital) | `desktopWidgetInstance.config.showDigitalSeconds` | custom: DesktopWidgets @ desktop (per-widget options) |
| 13 | Show date | `desktopWidgetInstance.config.showDate` | custom: DesktopWidgets @ desktop (per-widget options) |
| 14 | Automatic placement | `desktopWidgetInstance.config.autoPosition` | custom: DesktopWidgets @ desktop (per-widget options) |
| 15 | Show header | `desktopWidgetInstance.config.showHeader` | custom: DesktopWidgets @ desktop (per-widget options) |
| 16 | Graph time range | `desktopWidgetInstance.config.graphInterval` | custom: DesktopWidgets @ desktop (per-widget options) |
| 17 | CPU | `desktopWidgetInstance.config.showCpu` | custom: DesktopWidgets @ desktop (per-widget options) |
| 18 | CPU graph | `desktopWidgetInstance.config.showCpuGraph` | custom: DesktopWidgets @ desktop (per-widget options) |
| 19 | CPU temperature | `desktopWidgetInstance.config.showCpuTemp` | custom: DesktopWidgets @ desktop (per-widget options) |
| 20 | GPU temperature | `desktopWidgetInstance.config.showGpuTemp` | custom: DesktopWidgets @ desktop (per-widget options) |
| 21 | GPU | `desktopWidgetInstance.config.gpuPciId` | custom: DesktopWidgets @ desktop (per-widget options) |
| 22 | Memory | `desktopWidgetInstance.config.showMemory` | custom: DesktopWidgets @ desktop (per-widget options) |
| 23 | Memory graph | `desktopWidgetInstance.config.showMemoryGraph` | custom: DesktopWidgets @ desktop (per-widget options) |
| 24 | Network | `desktopWidgetInstance.config.showNetwork` | custom: DesktopWidgets @ desktop (per-widget options) |
| 25 | Network graph | `desktopWidgetInstance.config.showNetworkGraph` | custom: DesktopWidgets @ desktop (per-widget options) |
| 26 | Disk | `desktopWidgetInstance.config.showDisk` | custom: DesktopWidgets @ desktop (per-widget options) |
| 27 | Top processes | `desktopWidgetInstance.config.showTopProcesses` | custom: DesktopWidgets @ desktop (per-widget options) |
| 28 | Process count | `desktopWidgetInstance.config.topProcessCount` | custom: DesktopWidgets @ desktop (per-widget options) |
| 29 | Sort by | `desktopWidgetInstance.config.topProcessSortBy` | custom: DesktopWidgets @ desktop (per-widget options) |
| 30 | Layout | `desktopWidgetInstance.config.layoutMode` | custom: DesktopWidgets @ desktop (per-widget options) |
| 31 | Style | `desktopWidgetInstance.config.style` | custom: LockWidgets @ lock (lock-screen widget options) |
| 32 | Profile image | `desktopWidgetInstance.config.profileVisibility` | custom: LockWidgets @ lock (lock-screen widget options) |
| 33 | Password field | `desktopWidgetInstance.config.passwordVisibility` | custom: LockWidgets @ lock (lock-screen widget options) |
| 34 | Lock screen content | `desktopWidgetInstance.config.mode` | custom: LockWidgets @ lock (lock-screen widget options) |
| 35 | Background | `desktopWidgetInstance.config.background` | custom: LockWidgets @ lock (lock-screen widget options) |
| 36 | Show media player | `desktopWidgetInstance.config.showMediaPlayer` | custom: LockWidgets @ lock (lock-screen widget options) |
| 37 | Weather (split row: toggle + nav to weather page) | `desktopWidgetInstance.config.showWeather` | custom: LockWidgets @ lock (lock-screen widget options) |
| 38 | Show date | `desktopWidgetInstance.enabled` | custom: LockWidgets @ lock (lock-screen widget options) |
| 39 | Date format | `desktopWidgetInstance.config.format` | custom: LockWidgets @ lock (lock-screen widget options) |
| 40 | Color | `desktopWidgetInstance.config.colorMode / custom...` | custom: LockWidgets @ lock (lock-screen widget options) |
| 41 | Style | `desktopWidgetInstance.config.shape` | custom: LockWidgets @ lock (lock-screen widget options) |
| 42 | Plugin settings component | `desktopWidgetInstance.config.<pluginKey>` | custom: DesktopWidgets @ desktop (per-widget options) |
| 43 | Opacity | `desktopWidgetInstance.config.transparency` | custom: DesktopWidgets @ desktop (per-widget options) |
| 44 | Color | `desktopWidgetInstance.config.colorMode / custom...` | custom: DesktopWidgets @ desktop (per-widget options) |
| 45 | Displays | `desktopWidgetInstance.config.displayPreferences` | custom: DesktopWidgets @ desktop (per-widget options) |
| 46 | Reset Position |  | custom: DesktopWidgets @ desktop (per-widget options) |
| 47 | Reset Size |  | custom: DesktopWidgets @ desktop (per-widget options) |
| 48 | Show on overlay | `desktopWidgetInstance.config.showOnOverlay` | custom: DesktopWidgets @ desktop (per-widget options) |
| 49 | Show on overview | `desktopWidgetInstance.config.showOnOverview` | dropped: niri-only |
| 50 | Show on overview only | `desktopWidgetInstance.config.showOnOverviewOnly` | dropped: niri-only |
| 51 | Click through | `desktopWidgetInstance.config.clickThrough` | custom: DesktopWidgets @ desktop (per-widget options) |
| 52 | Sync position across displays | `desktopWidgetInstance.config.syncPositionAcross...` | custom: DesktopWidgets @ desktop (per-widget options) |
| 53 | archelon-shell ipc call desktopWidget toggleOverlay <instanceId> (copy) |  | dropped: copy-the-IPC-command helper; developer-only |

### `wellbeing` (Digital wellbeing)

6 controls: 1 main, 0 advanced, 5 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Weekly chart |  | custom: Wellbeing @ security |
| 2 | App usage list (tap to toggle limit) | `SettingsData.wellbeingAppLimits` | custom: Wellbeing @ security |
| 3 | Track screen time | `SettingsData.wellbeingEnabled` | main: security (wellbeingEnabled) |
| 4 | Daily limit | `SettingsData.wellbeingDailyLimit` | custom: Wellbeing @ security |
| 5 | <app> limit (DurationSteppers) + remove | `SettingsData.wellbeingAppLimits` | custom: Wellbeing @ security |
| 6 | Screen time history: Clear |  | custom: Wellbeing @ security |

### `notifications` (Notifications)

29 controls: 10 main, 16 advanced, 2 custom, 1 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Preview |  | main: notifications (call testNotification) |
| 2 | Position | `SettingsData.notificationPopupPosition` | main: notifications (after testNotification) |
| 3 | Focused display only | `SettingsData.notificationFocusedMonitor` | advanced: notifications/advanced |
| 4 | Over fullscreen | `SettingsData.notificationOverlayEnabled` | advanced: notifications/advanced |
| 5 | Compact | `SettingsData.notificationCompactMode` | main: notifications |
| 6 | Suppress duplicates | `SettingsData.notificationDedupeEnabled` | advanced: notifications/advanced |
| 7 | Body click runs default action | `SettingsData.notificationPopupBodyInvokesAction` | advanced: notifications/advanced |
| 8 | Low | `SettingsData.notificationTimeoutLow` | advanced: notifications/advanced |
| 9 | Normal | `SettingsData.notificationTimeoutNormal` | main: notifications |
| 10 | Critical | `SettingsData.notificationTimeoutCritical` | advanced: notifications/advanced |
| 11 | Ignore app-requested timeout | `SettingsData.notificationIgnoreAppTimeout` | advanced: notifications/advanced |
| 12 | Timeout progress bar | `SettingsData.notificationShowTimeoutBar` | advanced: notifications/advanced |
| 13 | Do not disturb | `SessionData.doNotDisturb` | main: notifications (session:doNotDisturb, after setDoNotDisturb) |
| 14 | Automatically enable while screen sharing | `SettingsData.notificationDndWhileScreenSharing` | main: notifications |
| 15 | Allow critical | `SettingsData.notificationDndAllowCritical` | main: notifications |
| 16 | DND bypass apps | `SettingsData.notificationRules` | custom: NotificationRules @ notifications (apps allowed in DND are rules with bypassDnd) |
| 17 | Rules |  | dropped: navigation row; the new sections link directly |
| 18 | Privacy mode | `SettingsData.notificationPopupPrivacyMode` | main: notifications |
| 19 | Lock screen content | `SettingsData lock widget instance "lockNotifica...` | custom: LockWidgets @ lock (lockNotifications widget mode) |
| 20 | History | `SettingsData.notificationHistoryEnabled` | main: notifications |
| 21 | Retention | `SettingsData.notificationHistoryMaxAgeDays` | main: notifications |
| 22 | Maximum entries | `SettingsData.notificationHistoryMaxCount` | advanced: notifications/advanced |
| 23 | Low | `SettingsData.notificationHistorySaveLow` | advanced: notifications/advanced |
| 24 | Normal | `SettingsData.notificationHistorySaveNormal` | advanced: notifications/advanced |
| 25 | Critical | `SettingsData.notificationHistorySaveCritical` | advanced: notifications/advanced |
| 26 | Summary font size | `SettingsData.notificationSummaryFontSize` | advanced: notifications/advanced (after testNotification) |
| 27 | Body font size | `SettingsData.notificationBodyFontSize` | advanced: notifications/advanced (after testNotification) |
| 28 | Foreground layers | `SettingsData.notificationForegroundLayers` | advanced: notifications/advanced |
| 29 | Animation duration | `SettingsData.notificationAnimationDuration` | advanced: notifications/advanced |

### `notification_rules` (Rules)

12 controls: 0 main, 0 advanced, 12 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Reset to default | `SettingsData.notificationRules` | custom: NotificationRules @ notifications |
| 2 | Rule list | `SettingsData.notificationRules` | custom: NotificationRules @ notifications |
| 3 | Muted app list | `SettingsData.notificationRules` | custom: NotificationRules @ notifications |
| 4 | Add rule |  | custom: NotificationRules @ notifications |
| 5 | Field | `rule.field` | custom: NotificationRules @ notifications |
| 6 | Match type | `rule.matchType` | custom: NotificationRules @ notifications |
| 7 | Pattern | `rule.pattern` | custom: NotificationRules @ notifications |
| 8 | Extra conditions | `rule.conditions[] {field, matchType, pattern}` | custom: NotificationRules @ notifications |
| 9 | Action | `rule.action` | custom: NotificationRules @ notifications |
| 10 | Priority | `rule.urgency` | custom: NotificationRules @ notifications |
| 11 | Allow in Do Not Disturb | `rule.bypassDnd` | custom: NotificationRules @ notifications |
| 12 | Save/Add |  | custom: NotificationRules @ notifications |

### `osd` (On-screen displays)

18 controls: 0 main, 16 advanced, 0 custom, 2 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Position scope |  | dropped: per-indicator position overrides; niche (one position for all) |
| 2 | Position | `SettingsData.osdPosition / SettingsData.osdPosi...` | advanced: notifications/osd (osdPosition) |
| 3 | Always show percentage | `SettingsData.osdAlwaysShowValue` | advanced: notifications/osd |
| 4 | Volume | `SettingsData.osdVolumeEnabled` | advanced: notifications/osd |
| 5 | Media volume | `SettingsData.osdMediaVolumeEnabled` | advanced: notifications/osd |
| 6 | Media playback | `SettingsData.osdMediaPlaybackEnabled` | advanced: notifications/osd |
| 7 | Brightness | `SettingsData.osdBrightnessEnabled` | advanced: notifications/osd |
| 8 | Idle inhibitor | `SettingsData.osdIdleInhibitorEnabled` | advanced: notifications/osd |
| 9 | Microphone mute | `SettingsData.osdMicMuteEnabled` | advanced: notifications/osd |
| 10 | Microphone volume | `SettingsData.osdMicVolumeEnabled` | advanced: notifications/osd |
| 11 | Caps lock | `SettingsData.osdCapsLockEnabled` | advanced: notifications/osd |
| 12 | Num lock | `SettingsData.osdNumLockEnabled` | advanced: notifications/osd |
| 13 | Keyboard layout | `SettingsData.osdKeyboardLayoutEnabled` | advanced: notifications/osd |
| 14 | Input method | `SettingsData.osdInputMethodEnabled` | advanced: notifications/osd |
| 15 | Touchpad | `SettingsData.osdTouchpadEnabled` | dropped: niri-only |
| 16 | Power profile | `SettingsData.osdPowerProfileEnabled` | advanced: notifications/osd |
| 17 | Audio output switch | `SettingsData.osdAudioOutputEnabled` | advanced: notifications/osd |
| 18 | Workspace Switch | `SettingsData.osdWorkspaceEnabled` | advanced: notifications/osd |

### `audio` (Audio)

8 controls: 1 main, 1 advanced, 6 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Mono Audio | `SettingsData.audioMono` | main: sound (after applyMonoAudio) |
| 2 | Show virtual devices | `SettingsData.audioShowStreamDevices` | advanced: sound/advanced |
| 3 | Output device list | `SessionData.hiddenOutputDeviceNames` | custom: AudioDevices @ sound |
| 4 | Max volume (per device) | `SessionData.deviceMaxVolumes[node.name]` | custom: AudioDevices @ sound |
| 5 | Disable card |  | custom: AudioDevices @ sound |
| 6 | Disabled cards / Enable card |  | custom: AudioDevices @ sound |
| 7 | Input device list | `SessionData.hiddenInputDeviceNames` | custom: AudioDevices @ sound |
| 8 | Custom name | `AudioService.deviceAliases[node.name]` | custom: AudioDevices @ sound |

### `sounds` (Sounds)

8 controls: 6 main, 0 advanced, 0 custom, 2 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | System sounds | `SettingsData.soundsEnabled` | main: sound |
| 2 | Sound theme | `SettingsData.useSystemSoundTheme (+ gsettings o...` | dropped: freedesktop sound theme picker (dynamic list); built-in sounds |
| 3 | Login | `SettingsData.soundLogin` | main: sound |
| 4 | New notification | `SettingsData.soundNewNotification` | main: sound |
| 5 | Volume changed | `SettingsData.soundVolumeChanged` | main: sound |
| 6 | Plugged in | `SettingsData.soundPluggedIn` | main: sound |
| 7 | Mute during media playback | `SettingsData.muteSoundsWhenMediaPlaying` | main: sound |
| 8 | System sounds are not available. Install %1 for sound support. |  | dropped: static note |

### `media_player` (Media player)

10 controls: 1 main, 3 advanced, 1 custom, 5 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Scroll song title | `SettingsData.scrollTitleEnabled` | advanced: sound/advanced |
| 2 | Audio visualizer | `SettingsData.audioVisualizerEnabled` | advanced: sound/advanced |
| 3 | Bluetooth media controls | `SettingsData.bluetoothMprisEnabled` | main: bluetooth (bluetoothMprisEnabled) |
| 4 | Dashboard › Media |  | dropped: navigation row; the new sections link directly |
| 5 | Volume step | `SettingsData.audioWheelScrollAmount` | advanced: sound/advanced (slider 1-25 %) |
| 6 | Lyrics | `SettingsData.dashOptions.media.lyrics (via Dash...` | custom: DashboardTabs @ desktop/advanced (dashOptions.media.lyrics) |
| 7 | Reset to default | `SettingsData.mediaLyricsProviders` | dropped: lyrics provider order; defaults kept |
| 8 | Provider order + enable | `SettingsData.mediaLyricsProviders` | dropped: lyrics provider order; defaults kept |
| 9 | Name | `SettingsData.mediaExcludePlayers` | dropped: excluded media players list; niche |
| 10 | Excluded player list | `SettingsData.mediaExcludePlayers` | dropped: excluded media players list; niche |

### `display_config` (Configuration)

35 controls: 0 main, 2 advanced, 25 custom, 8 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Include setup banner |  | dropped: compositor include banner; Archelon's hyprland.lua always loads the DMS-generated files |
| 2 | Auto | `SettingsData.displayProfileAutoSelect` | custom: DisplayArrangement @ displays |
| 3 | Profile | `SessionData.activeDisplayProfile[CompositorServ...` | custom: DisplayArrangement @ displays |
| 4 | New profile |  | custom: DisplayArrangement @ displays |
| 5 | Edit monitors |  | custom: DisplayArrangement @ displays |
| 6 | Delete profile |  | custom: DisplayArrangement @ displays |
| 7 | Monitor canvas |  | custom: DisplayArrangement @ displays |
| 8 | Snap | `SettingsData.displaySnapToEdge` | advanced: displays/advanced (displaySnapToEdge) |
| 9 | Name format | `SettingsData.displayNameMode` | advanced: displays/advanced (displayNameMode) |
| 10 | N disconnected — Show/Hide | `SettingsData.displayShowDisconnected` | custom: DisplayArrangement @ displays |
| 11 | Delete (disconnected output) |  | custom: DisplayArrangement @ displays |
| 12 | Resolution & refresh |  | custom: DisplayArrangement @ displays |
| 13 | Scale |  | custom: DisplayArrangement @ displays |
| 14 | Transform |  | custom: DisplayArrangement @ displays |
| 15 | Variable refresh rate (generic) |  | custom: DisplayArrangement @ displays |
| 16 | Variable refresh rate (Hyprland) |  | custom: DisplayArrangement @ displays |
| 17 | Variable refresh rate (niri) |  | custom: DisplayArrangement @ displays |
| 18 | Color Profile (ICC) |  | custom: DisplayArrangement @ displays |
| 19 | Color Temperature | `ICCService.outputTemps[outputName]` | custom: DisplayArrangement @ displays |
| 20 | Disable output |  | custom: DisplayArrangement @ displays |
| 21 | Mirror display |  | custom: DisplayArrangement @ displays |
| 22 | 10-bit color |  | custom: DisplayArrangement @ displays |
| 23 | Color gamut |  | custom: DisplayArrangement @ displays |
| 24 | SDR transfer function |  | custom: DisplayArrangement @ displays |
| 25 | SDR brightness |  | custom: DisplayArrangement @ displays |
| 26 | SDR saturation |  | custom: DisplayArrangement @ displays |
| 27 | Disable output |  | dropped: niri-only |
| 28 | Focus at startup |  | dropped: niri-only |
| 29 | Max bits per channel |  | dropped: niri-only |
| 30 | Hot corners |  | dropped: niri-only |
| 31 | Hot corner selection |  | dropped: niri-only |
| 32 | Window gaps (px) / Default width (%) / Preset widths (%) |  | dropped: niri-only |
| 33 | Center single column |  | dropped: niri-only |
| 34 | Discard |  | custom: DisplayArrangement @ displays |
| 35 | Apply changes |  | custom: DisplayArrangement @ displays |

### `display_gamma` (Gamma control)

16 controls: 0 main, 3 advanced, 13 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Gamma | `SessionData.displayGamma` | advanced: displays/advanced (session:displayGamma, after applyDisplayGamma) |
| 2 | Contrast | `SessionData.displayContrast` | advanced: displays/advanced (session:displayContrast, after applyDisplayContrast) |
| 3 | Night mode | `SessionData.nightModeEnabled (NightModeService....` | custom: NightLight @ displays |
| 4 | Color Temperature / Night temperature | `SessionData.nightModeTemperature` | custom: NightLight @ displays |
| 5 | Day temperature | `SessionData.nightModeHighTemperature` | custom: NightLight @ displays |
| 6 | Automatic control | `SessionData.nightModeAutoEnabled` | custom: NightLight @ displays |
| 7 | Mode | `SessionData.nightModeAutoMode` | custom: NightLight @ displays |
| 8 | Start / End | `SessionData.nightModeStartHour, nightModeStartM...` | custom: NightLight @ displays |
| 9 | Transition duration | `SessionData.nightModeTransitionMinutes` | custom: NightLight @ displays |
| 10 | Use IP Location | `SessionData.nightModeUseIPLocation` | custom: NightLight @ displays |
| 11 | Latitude / Longitude | `SessionData.latitude, SessionData.longitude` | custom: NightLight @ displays |
| 12 | Location search | `SessionData.nightModeLocationName` | custom: NightLight @ displays |
| 13 | Current temperature / period / sunrise / sunset / next transition |  | custom: NightLight @ displays |
| 14 | Fullscreen windows | `SettingsData.nightModeExcludeFullscreen` | advanced: displays/advanced (nightModeExcludeFullscreen) |
| 15 | Excluded apps | `SettingsData.nightModeExcludedApps` | custom: NightLight @ displays (excluded apps) |
| 16 | Excluded app list | `SettingsData.nightModeExcludedApps` | custom: NightLight @ displays (excluded apps) |

### `display_widgets` (Display assignment)

6 controls: 0 main, 0 advanced, 4 custom, 2 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Name format | `SettingsData.displayNameMode` | dropped: duplicate of display_config#9 |
| 2 | Display list |  | custom: DisplayArrangement @ displays |
| 3 | Displays | `SettingsData.screenPreferences[componentId] / b...` | custom: BarList @ desktop for bars; per-display placement of notifications/OSD/toasts dropped (niche) |
| 4 | Show on last display | `SettingsData.showOnLastDisplay[componentId] / b...` | custom: BarList @ desktop for bars; others dropped (niche) |
| 5 | Hide on last display | `barConfig.hideOnLastDisplay` | custom: BarList @ desktop |
| 6 | Focused display only | `SettingsData.notificationFocusedMonitor` | dropped: duplicate of notifications#3 |

### `keyboard` (Keyboard)

12 controls: 3 main, 4 advanced, 3 custom, 2 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Compositor include setup banner |  | dropped: compositor include banner; Archelon's hyprland.lua always loads the DMS-generated files |
| 2 | Super ring |  | dropped: the ring is gone (holding Super still shows the bar's workspace numbers) |
| 3 | Layouts | `SettingsData.keyboardLayouts` | custom: KeyboardLayouts @ input |
| 4 | Switch layout shortcut | `SettingsData.keyboardOptions` | custom: KeyboardLayouts @ input (switch-layout presets) |
| 5 | XKB options | `SettingsData.keyboardOptions` | advanced: input/advanced (keyboardOptions) |
| 6 | Variant | `SettingsData.keyboardVariants` | custom: KeyboardLayouts @ input (variants) |
| 7 | Model | `SettingsData.keyboardModel` | advanced: input/advanced |
| 8 | Keymap file | `SettingsData.keyboardKeymapFile` | advanced: input/advanced |
| 9 | Remember layout | `SettingsData.keyboardTrackLayout` | dropped: niri-only |
| 10 | Num Lock at startup | `SettingsData.keyboardNumlock` | advanced: input/advanced |
| 11 | Repeat delay | `SettingsData.keyboardRepeatDelay` | main: input (off = 0 → default 600 ms) |
| 12 | Repeat rate | `SettingsData.keyboardRepeatRate` | main: input (off = 0 → default 25/s) |

### `mouse_touchpad` (Mouse & touchpad)

24 controls: 8 main, 12 advanced, 0 custom, 4 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Compositor include setup banner |  | dropped: compositor include banner; Archelon's hyprland.lua always loads the DMS-generated files |
| 2 | Focus follows mouse | `SettingsData.focusFollowsMouse` | main: input (focusFollowsMouse as a choice -1/1/0) |
| 3 | Swallow focus click | `SettingsData.hyprlandSwallowFocusClick` | advanced: input/advanced |
| 4 | Pointer speed | `SettingsData.mouseAccelSpeed` | main: input (real range -1..1) |
| 5 | Natural scrolling | `SettingsData.mouseNaturalScroll` | main: input |
| 6 | Scroll speed | `SettingsData.mouseScrollFactor` | advanced: input/advanced (real range 0.1..3) |
| 7 | Left-handed | `SettingsData.mouseLeftHanded` | main: input |
| 8 | Acceleration profile | `SettingsData.mouseAccelProfile` | advanced: input/advanced |
| 9 | Scroll method | `SettingsData.mouseScrollMethod` | advanced: input/advanced |
| 10 | Middle click emulation | `SettingsData.mouseMiddleEmulation` | dropped: niri/MangoWC-only |
| 11 | Tap to click | `SettingsData.touchpadTapToClick` | main: input |
| 12 | Pointer speed | `SettingsData.touchpadAccelSpeed` | main: input |
| 13 | Natural scrolling | `SettingsData.touchpadNaturalScroll` | main: input |
| 14 | Scroll speed | `SettingsData.touchpadScrollFactor` | advanced: input/advanced |
| 15 | Pinch sensitivity | `SettingsData.touchpadPinchSensitivity` | dropped: niri-only |
| 16 | Tap and drag | `SettingsData.touchpadTapAndDrag` | advanced: input/advanced |
| 17 | Drag lock | `SettingsData.touchpadDragLock` | advanced: input/advanced |
| 18 | Acceleration profile | `SettingsData.touchpadAccelProfile` | advanced: input/advanced |
| 19 | Scroll method | `SettingsData.touchpadScrollMethod` | advanced: input/advanced |
| 20 | Click method | `SettingsData.touchpadClickMethod` | advanced: input/advanced |
| 21 | Disable while typing | `SettingsData.touchpadDisableWhileTyping` | main: input |
| 22 | Disable with external mouse | `SettingsData.touchpadDisableOnExternalMouse` | dropped: niri/MangoWC-only |
| 23 | Middle click emulation | `SettingsData.touchpadMiddleEmulation` | advanced: input/advanced |
| 24 | Tablet input | `SettingsData.hyprlandTabletEnabled` | advanced: input/advanced |

### `power_sleep` (Power & sleep)

25 controls: 5 main, 16 advanced, 3 custom, 1 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Power source |  | dropped: page-local AC/battery switch; both key families are shown |
| 2 | Automatically lock after | `SettingsData.acLockTimeout / SettingsData.batte...` | main: lock (acLockTimeout, batteryLockTimeout) |
| 3 | Turn off displays after | `SettingsData.acMonitorTimeout / SettingsData.ba...` | main: power (acMonitorTimeout, batteryMonitorTimeout) |
| 4 | Turn off displays after lock | `SettingsData.acPostLockMonitorTimeout / Setting...` | advanced: lock/advanced (acPostLockMonitorTimeout, batteryPostLockMonitorTimeout) |
| 5 | Suspend system after | `SettingsData.acSuspendTimeout / SettingsData.ba...` | main: power (acSuspendTimeout, batterySuspendTimeout) |
| 6 | Suspend behavior | `SettingsData.acSuspendBehavior / SettingsData.b...` | advanced: power/advanced (acSuspendBehavior, batterySuspendBehavior) |
| 7 | Lock before suspend | `SettingsData.lockBeforeSuspend` | main: lock (lockBeforeSuspend) |
| 8 | Fade to lock screen | `SettingsData.fadeToLockEnabled` | main: lock (fadeToLockEnabled) |
| 9 | Lock fade grace period | `SettingsData.fadeToLockGracePeriod` | advanced: lock/advanced |
| 10 | Fade to display off | `SettingsData.fadeToDpmsEnabled` | advanced: power/advanced |
| 11 | Display fade grace period | `SettingsData.fadeToDpmsGracePeriod` | advanced: power/advanced |
| 12 | Grid layout | `SettingsData.powerMenuGridLayout` | advanced: power/advanced |
| 13 | Default selected action | `SettingsData.powerMenuDefaultAction` | advanced: power/advanced |
| 14 | Show reboot / Show log out / Show power off / Show lock / Show susp... | `SettingsData.powerMenuActions` | custom: PowerMenuActions @ power/advanced |
| 15 | Firmware setup | `SettingsData.powerMenuFirmwareSetup` | advanced: power/advanced |
| 16 | Add entry | `SettingsData.powerMenuBootEntries` | custom: PowerMenuActions @ power/advanced (boot entries) |
| 17 | Boot entry rows (label, Boot<id>) with delete | `SettingsData.powerMenuBootEntries` | custom: PowerMenuActions @ power/advanced (boot entries) |
| 18 | Hold to confirm | `SettingsData.powerActionConfirm` | advanced: power/advanced |
| 19 | Hold duration | `SettingsData.powerActionHoldDuration` | advanced: power/advanced |
| 20 | Lock | `SettingsData.customPowerActionLock` | advanced: power/advanced |
| 21 | Log out | `SettingsData.customPowerActionLogout` | advanced: power/advanced |
| 22 | Suspend | `SettingsData.customPowerActionSuspend` | advanced: power/advanced |
| 23 | Hibernate | `SettingsData.customPowerActionHibernate` | advanced: power/advanced |
| 24 | Reboot | `SettingsData.customPowerActionReboot` | advanced: power/advanced |
| 25 | Power off | `SettingsData.customPowerActionPowerOff` | advanced: power/advanced |

### `battery` (Battery)

19 controls: 5 main, 12 advanced, 0 custom, 2 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Battery status (icon, level %, status, AC/battery, estimated time, ... |  | dropped: battery status card; the bar's battery popout shows it |
| 2 | Battery history chart |  | dropped: battery history chart; the bar's battery popout shows it |
| 3 | Charge limit | `SettingsData.batteryChargeLimit` | main: power (batteryChargeLimit) |
| 4 | Scale battery level to charge limit | `SettingsData.batteryScaleToChargeLimit` | advanced: power/advanced |
| 5 | Scale low and critical alert thresholds | `SettingsData.batteryScaleAlertThresholds` | advanced: power/advanced |
| 6 | Apply to hardware |  | main: power (call applyChargeLimit) |
| 7 | Notify when limit is reached | `SettingsData.batteryNotifyChargeLimit` | advanced: power/advanced |
| 8 | Alert style | `SettingsData.batteryChargeLimitNotificationType` | advanced: power/advanced |
| 9 | Low threshold | `SettingsData.batteryLowThreshold` | advanced: power/advanced |
| 10 | Low notification | `SettingsData.batteryNotifyLow` | advanced: power/advanced |
| 11 | Alert style | `SettingsData.batteryLowNotificationType` | advanced: power/advanced |
| 12 | Critical threshold | `SettingsData.batteryCriticalThreshold` | advanced: power/advanced |
| 13 | Pulse animation | `SettingsData.batteryCriticalAnimation` | advanced: power/advanced |
| 14 | Critical notification | `SettingsData.batteryNotifyCritical` | advanced: power/advanced |
| 15 | Alert style | `SettingsData.batteryCriticalNotificationType` | advanced: power/advanced |
| 16 | Auto power saver | `SettingsData.batteryAutoPowerSaver` | main: power |
| 17 | Lower display refresh rate on battery | `SettingsData.lowerDisplayRefreshRateOnBattery` | advanced: power/advanced |
| 18 | Profile on AC | `SettingsData.acProfileName` | main: power |
| 19 | Profile on battery | `SettingsData.batteryProfileName` | main: power |

### `keybinds` (Keyboard shortcuts)

22 controls: 1 main, 0 advanced, 21 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Search shortcuts... (or press a shortcut while focused) |  | custom: Shortcuts @ input |
| 2 | Category chips (All, Overrides, ...categories) |  | custom: Shortcuts @ input |
| 3 | Setup (create dms binds include) |  | custom: Shortcuts @ input |
| 4 | Keybind rows (desc/action, category · Release: · status, key chips) |  | custom: Shortcuts @ input |
| 5 | Remove shortcut (confirm) |  | custom: Shortcuts @ input |
| 6 | Reset to default (confirm) |  | custom: Shortcuts @ input |
| 7 | Cheatsheet |  | main: input (call showShortcutCheatsheet) |
| 8 | Add shortcut |  | custom: Shortcuts @ input |
| 9 | Key recorder (per key; New key button) |  | custom: Shortcuts @ input |
| 10 | Action type |  | custom: Shortcuts @ input |
| 11 | DMS action |  | custom: Shortcuts @ input |
| 12 | Compositor category + action (or Custom text) |  | custom: Shortcuts @ input |
| 13 | Command (spawn) |  | custom: Shortcuts @ input |
| 14 | Shell command |  | custom: Shortcuts @ input |
| 15 | DMS action args (amount, device, dashboard Tab: Overview/Media/Wall... |  | custom: Shortcuts @ input |
| 16 | Compositor action args |  | custom: Shortcuts @ input |
| 17 | Release action (niri trigger both) |  | custom: Shortcuts @ input |
| 18 | Title / description |  | custom: Shortcuts @ input |
| 19 | Bind option chips |  | custom: Shortcuts @ input |
| 20 | Cooldown |  | custom: Shortcuts @ input |
| 21 | Save |  | custom: Shortcuts @ input |
| 22 | Cancel |  | custom: Shortcuts @ input |

### `network_wifi` (Wi-Fi)

16 controls: 0 main, 0 advanced, 16 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Wi-Fi (radio) |  | custom: WifiList @ network |
| 2 | Device |  | custom: WifiList @ network |
| 3 | Interface / IP address / Signal (info rows) |  | custom: WifiList @ network |
| 4 | Hidden network |  | custom: WifiList @ network |
| 5 | Scan |  | custom: WifiList @ network |
| 6 | Network rows |  | custom: WifiList @ network |
| 7 | Autoconnect (per network, expanded) |  | custom: WifiList @ network |
| 8 | Saved network rows (expandable card) |  | custom: WifiList @ network |
| 9 | Autoconnect (per saved network) |  | custom: WifiList @ network |
| 10 | SSID |  | custom: WifiList @ network/advanced (show: "hotspot") |
| 11 | Password |  | custom: WifiList @ network/advanced (show: "hotspot") |
| 12 | Device |  | custom: WifiList @ network/advanced (show: "hotspot") |
| 13 | Band |  | custom: WifiList @ network/advanced (show: "hotspot") |
| 14 | Cancel / Edit |  | custom: WifiList @ network/advanced (show: "hotspot") |
| 15 | Save |  | custom: WifiList @ network/advanced (show: "hotspot") |
| 16 | Start / Save & Start / Stop |  | custom: WifiList @ network/advanced (show: "hotspot") |

### `network_ethernet` (Ethernet)

4 controls: 0 main, 0 advanced, 4 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Summary (N adapters / connected) |  | custom: EthernetList @ network |
| 2 | Adapter rows (name, state, IP; expand for IP/Speed/MAC/Driver/State) |  | custom: EthernetList @ network |
| 3 | Disconnect adapter |  | custom: EthernetList @ network |
| 4 | Wired connection rows (id, Active) |  | custom: EthernetList @ network |

### `network_vpn` (VPN)

6 controls: 0 main, 0 advanced, 6 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Unavailable / No VPN profiles notes |  | custom: VpnList @ network |
| 2 | Profile rows (VpnProfileDelegate from Modules/ControlCenter/Details) |  | custom: VpnList @ network |
| 3 | Autoconnect (per profile, expanded) |  | custom: VpnList @ network |
| 4 | Credentials: username, password, Save credentials |  | custom: VpnList @ network |
| 5 | Delete VPN (confirm) |  | custom: VpnList @ network |
| 6 | Import VPN (FAB -> FileBrowserModal, .ovpn/.conf) |  | custom: VpnList @ network |

### `network_cellular` (Cellular)

3 controls: 0 main, 0 advanced, 3 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Cellular (radio) |  | custom: CellularList @ network/advanced |
| 2 | Modem rows (name, state, ip) connect/disconnect |  | custom: CellularList @ network/advanced |
| 3 | Cellular profile rows |  | custom: CellularList @ network/advanced |

### `network_status` (Status)

2 controls: 0 main, 1 advanced, 0 custom, 1 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Backend / Status / Primary (info) |  | dropped: backend/status info; the lists show connection state |
| 2 | Preference |  | advanced: network/advanced (cmd:networkPreference) |

### `user_accounts` (Users & accounts)

3 controls: 0 main, 1 advanced, 1 custom, 1 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Profile image (UserInfoService.fullName // UserInfoService.username) |  | custom: UserList @ lock (profile picture) |
| 2 | Avatar ring | `SettingsData.avatarRing` | advanced: lock/advanced (avatarRing) |
| 3 | Accounts |  | dropped: navigation row; the new sections link directly |

### `users` (Accounts)

5 controls: 0 main, 0 advanced, 5 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | User rows (one per UsersService.users entry: username, gecos · UID,... |  | custom: UserList @ lock |
| 2 | Allow / Remove greeter login access (per user, with ConfirmModal) |  | custom: UserList @ lock |
| 3 | Make admin / Remove admin (per user, with ConfirmModal) |  | custom: UserList @ lock |
| 4 | Delete user (per user, with ConfirmModal) |  | custom: UserList @ lock |
| 5 | Add user (FAB) |  | custom: UserList @ lock |

### `user_create` (Add user)

6 controls: 0 main, 0 advanced, 6 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Username |  | custom: UserList @ lock (add user) |
| 2 | Password |  | custom: UserList @ lock (add user) |
| 3 | Confirm password |  | custom: UserList @ lock (add user) |
| 4 | Grant administrator privileges |  | custom: UserList @ lock (add user) |
| 5 | Allow greeter login access |  | custom: UserList @ lock (add user) |
| 6 | Add user |  | custom: UserList @ lock (add user) |

### `lock_screen` (Lock screen)

38 controls: 0 main, 13 advanced, 18 custom, 7 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Lock screen widget list | `SettingsData.lockScreenWidgetInstances` | custom: LockWidgets @ lock |
| 2 | Reset to default |  | custom: LockWidgets @ lock |
| 3 | Font | `SettingsData.lockScreenFontFamily` | custom: FontPicker @ lock/advanced (lockScreenFontFamily) |
| 4 | Background | `SettingsData.lockScreenWallpaperPath` | custom: WallpaperPicker @ lock (target "lock") |
| 5 | Wallpaper fill mode | `SettingsData.lockScreenWallpaperFillMode` | advanced: lock/advanced |
| 6 | Power off displays on lock | `SettingsData.lockScreenPowerOffMonitorsOnLock` | advanced: lock/advanced |
| 7 | Lock at startup | `SettingsData.lockAtStartup` | advanced: lock/advanced |
| 8 | Lock before suspend | `SettingsData.lockBeforeSuspend` | dropped: duplicate of power_sleep#7 |
| 9 | Play video on lock | `SettingsData.lockScreenVideoEnabled` | advanced: lock/advanced |
| 10 | Path | `SettingsData.lockScreenVideoPath` | advanced: lock/advanced |
| 11 | Automatic cycling | `SettingsData.lockScreenVideoCycling` | advanced: lock/advanced |
| 12 | Use system PAM authentication | `SettingsData.lockPamExternallyManaged` | advanced: lock/advanced |
| 13 | Fingerprint | `SettingsData.enableFprint` | advanced: lock/advanced (enableFprint; set up with the Fingerprint component) |
| 14 | Security key | `SettingsData.enableU2f` | advanced: lock/advanced |
| 15 | Security key mode | `SettingsData.u2fMode` | advanced: lock/advanced |
| 16 | Security key shortcut | `SettingsData.lockScreenSecurityKeyShortcutEnabled` | advanced: lock/advanced |
| 17 | Key combination | `SettingsData.lockScreenSecurityKeyShortcut` | advanced: lock/advanced (text) |
| 18 | Lock screen displays | `SettingsData.screenPreferences.lockScreen` | dropped: lock screen on selected displays only (nested screenPreferences.lockScreen); niche |
| 19 | Inactive display color | `SettingsData.lockScreenInactiveColor` | dropped: goes with #18 |
| 20 | Authentication source | `SettingsData.lockPamPath` | dropped: custom PAM service paths (validated through dms auth); developer-only |
| 21 | Path (custom PAM) + Apply changes | `SettingsData.lockPamPath` | dropped: custom PAM service paths (validated through dms auth); developer-only |
| 22 | Security key PAM source | `SettingsData.lockU2fPamPath` | dropped: custom PAM service paths (validated through dms auth); developer-only |
| 23 | Path (custom U2F PAM) + Apply changes | `SettingsData.lockU2fPamPath` | dropped: custom PAM service paths (validated through dms auth); developer-only |
| 24 | loginctl integration | `SettingsData.loginctlLockIntegration` | advanced: lock/advanced (loginctlLockIntegration) |
| 25 | Browse plugins |  | custom: LockWidgets @ lock |
| 26 | Edit widgets |  | custom: LockWidgets @ lock |
| 27 | Add widget |  | custom: LockWidgets @ lock |
| 28 | lockAuth: Style |  | custom: LockWidgets @ lock |
| 29 | lockAuth: Profile image |  | custom: LockWidgets @ lock |
| 30 | lockAuth: Password field |  | custom: LockWidgets @ lock |
| 31 | lockDate: Show date |  | custom: LockWidgets @ lock |
| 32 | lockDate: Date format |  | custom: LockWidgets @ lock |
| 33 | lockDate: Color |  | custom: LockWidgets @ lock |
| 34 | lockNotifications: Lock screen content |  | custom: LockWidgets @ lock |
| 35 | lockPower: Style (button shape) |  | custom: LockWidgets @ lock |
| 36 | lockStatus: Background |  | custom: LockWidgets @ lock |
| 37 | lockStatus: Show media player |  | custom: LockWidgets @ lock |
| 38 | lockStatus: Weather (split row: toggle + nav to 'weather' page) |  | custom: LockWidgets @ lock |

### `greeter` (Greeter)

19 controls: 4 main, 0 advanced, 10 custom, 5 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Greeter state (Linked / Linked as a snapshot / Not active / Not lin... |  | custom: GreeterSync @ lock |
| 2 | Authentication |  | dropped: navigation row; the new sections link directly |
| 3 | Follow lock screen | `SettingsData.greeterFollowLockScreen` | main: lock (greeterFollowLockScreen) |
| 4 | Greeter widget list | `SettingsData.greeterWidgetInstances` | custom: LockWidgets @ lock (greeter widgets) |
| 5 | Reset to default |  | custom: LockWidgets @ lock |
| 6 | Wallpaper & colors |  | dropped: navigation row; the new sections link directly |
| 7 | Fonts & motion |  | dropped: navigation row; the new sections link directly |
| 8 | Lock screen |  | dropped: navigation row; the new sections link directly |
| 9 | Remember last session | `SettingsData.greeterRememberLastSession` | main: lock |
| 10 | Remember last user | `SettingsData.greeterRememberLastUser` | main: lock |
| 11 | Auto-login on startup | `SettingsData.greeterAutoLogin` | main: lock (greeterAutoLogin) |
| 12 | Run full sync |  | custom: GreeterSync @ lock |
| 13 | Check status |  | custom: GreeterSync @ lock |
| 14 | Unlink login screen |  | custom: GreeterSync @ lock |
| 15 | Requirements note + docs link (Site.docs + /dms-greeter/installation) |  | dropped: upstream link/branding |
| 16 | Revert |  | custom: GreeterSync @ lock (revert pending) |
| 17 | Apply changes |  | custom: GreeterSync @ lock (apply pending) |
| 18 | Edit widgets |  | custom: LockWidgets @ lock |
| 19 | Add widget |  | custom: LockWidgets @ lock |

### `greeter_auth` (Authentication)

5 controls: 0 main, 3 advanced, 2 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Use system PAM authentication | `SettingsData.greeterPamExternallyManaged` | advanced: lock/advanced |
| 2 | Fingerprint at login | `SettingsData.greeterEnableFprint` | advanced: lock/advanced |
| 3 | Security key at login | `SettingsData.greeterEnableU2f` | advanced: lock/advanced |
| 4 | Revert |  | custom: GreeterSync @ lock |
| 5 | Apply changes |  | custom: GreeterSync @ lock |

### `default_apps` (Default apps)

15 controls: 0 main, 0 advanced, 15 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Web browser |  | custom: DefaultApps @ apps |
| 2 | Mail |  | custom: DefaultApps @ apps |
| 3 | Maps |  | custom: DefaultApps @ apps |
| 4 | File manager |  | custom: DefaultApps @ apps |
| 5 | Terminal |  | custom: DefaultApps @ apps |
| 6 | Calendar |  | custom: DefaultApps @ apps |
| 7 | Archive manager |  | custom: DefaultApps @ apps |
| 8 | Text editor |  | custom: DefaultApps @ apps |
| 9 | PDF reader |  | custom: DefaultApps @ apps |
| 10 | Word processor |  | custom: DefaultApps @ apps |
| 11 | Spreadsheet |  | custom: DefaultApps @ apps |
| 12 | Presentation |  | custom: DefaultApps @ apps |
| 13 | Image viewer |  | custom: DefaultApps @ apps |
| 14 | Video player |  | custom: DefaultApps @ apps |
| 15 | Music player |  | custom: DefaultApps @ apps |

### `autostart` (Autostart apps)

10 controls: 0 main, 0 advanced, 10 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | xdg-desktop-autostart.target not active note + Docs link (Site.docs... |  | custom: AutostartList @ apps |
| 2 | Type |  | custom: AutostartList @ apps |
| 3 | App |  | custom: AutostartList @ apps |
| 4 | Command (wrapper) |  | custom: AutostartList @ apps |
| 5 | Name |  | custom: AutostartList @ apps |
| 6 | Command |  | custom: AutostartList @ apps |
| 7 | Add to autostart |  | custom: AutostartList @ apps |
| 8 | Clear All |  | custom: AutostartList @ apps |
| 9 | Entry rows (name, exec, icon) with enable toggle and delete |  | custom: AutostartList @ apps |
| 10 | Generate override |  | custom: AutostartList @ apps |

### `time_weather` (Time & weather)

14 controls: 4 main, 5 advanced, 0 custom, 5 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Format | `SettingsData.clockFormat` | main: system (clockFormat) |
| 2 | Show seconds | `SettingsData.showSeconds` | main: system |
| 3 | Leading zero on hours | `SettingsData.padHours12Hour` | advanced: system/advanced |
| 4 | Show AM/PM | `SettingsData.showAmPm` | advanced: system/advanced |
| 5 | Show week number | `SettingsData.showWeekNumber` | advanced: system/advanced |
| 6 | First day of week | `SettingsData.firstDayOfWeek` | main: system |
| 7 | Bar format | `SettingsData.clockDateFormat` | main: system (clockDateFormat presets) |
| 8 | Format (custom bar date format) | `SettingsData.clockDateFormat` | dropped: free-form date format field; presets kept, a custom value still shows |
| 9 | Lock screen format | `SettingsData.lockDateFormat` | advanced: system/advanced (lockDateFormat) |
| 10 | Format (custom lock date format) | `SettingsData.lockDateFormat` | dropped: free-form date format field |
| 11 | Format legend |  | dropped: goes with the free-form fields |
| 12 | Calendar backend | `SettingsData.calendarBackend` | advanced: system/advanced (calendarBackend) |
| 13 | Default task list | `SettingsData.defaultTaskCalendarId` | dropped: task list for the built-in calendar; niche |
| 14 | Weather |  | dropped: navigation row; the new sections link directly |

### `weather` (Weather)

11 controls: 3 main, 1 advanced, 3 custom, 4 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Weather | `SettingsData.weatherEnabled` | main: system |
| 2 | Imperial units | `SettingsData.useFahrenheit` | main: system (useFahrenheit) |
| 3 | Wind speed in m/s | `SettingsData.windSpeedUnit` | advanced: system/advanced (windSpeedUnit as a choice) |
| 4 | Auto location | `SettingsData.useAutoLocation` | main: system (useAutoLocation) |
| 5 | Location search | `SessionData.weatherLocation (read via SettingsD...` | custom: WeatherLocation @ system |
| 6 | Custom location (Latitude / Longitude + Apply) | `SessionData.weatherCoordinates (read via Settin...` | custom: WeatherLocation @ system |
| 7 | Reset to default (header action) | `SettingsData.weatherProviders` | dropped: weather provider order; defaults kept |
| 8 | Provider order + enable (drag to reorder) | `SettingsData.weatherProviders` | dropped: weather provider order; defaults kept |
| 9 | Lock screen | `lockStatus widget instance config.showWeather (...` | custom: LockWidgets @ lock (lockStatus showWeather) |
| 10 | Dashboard |  | dropped: navigation row; the new sections link directly |
| 11 | Bar widgets |  | dropped: navigation row; the new sections link directly |

### `locale` (Locale)

2 controls: 0 main, 0 advanced, 2 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Language | `SessionData.locale` | custom: Language @ system |
| 2 | Time and date | `SessionData.timeLocale` | custom: Language @ system |

### `running_apps` (Running apps)

3 controls: 0 main, 0 advanced, 3 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Reset to default (header) | `SettingsData.appIdSubstitutions` | custom: RunningApps @ apps/advanced |
| 2 | Substitution rows (Pattern / Replacement / Type, delete) | `SettingsData.appIdSubstitutions` | custom: RunningApps @ apps/advanced |
| 3 | Add substitution (FAB) | `SettingsData.appIdSubstitutions` | custom: RunningApps @ apps/advanced |

### `clipboard` (Clipboard)

13 controls: 0 main, 5 advanced, 8 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | DMS service is not connected / Failed to load clipboard configuration |  | custom: ClipboardSettings @ security |
| 2 | Enabled | `dms daemon clipboard config .disabled (inverted)` | custom: ClipboardSettings @ security |
| 3 | Maximum entries | `dms daemon clipboard config .maxHistory` | custom: ClipboardSettings @ security |
| 4 | Maximum entry size | `dms daemon clipboard config .maxEntrySize` | custom: ClipboardSettings @ security |
| 5 | Auto-clear after | `dms daemon clipboard config .autoClearDays` | custom: ClipboardSettings @ security |
| 6 | Maximum pinned entries | `dms daemon clipboard config .maxPinned` | custom: ClipboardSettings @ security |
| 7 | Clear at startup | `dms daemon clipboard config .clearAtStartup` | custom: ClipboardSettings @ security |
| 8 | Click to paste | `SettingsData.clipboardClickToPaste` | advanced: security/advanced |
| 9 | Enter to paste | `SettingsData.clipboardEnterToPaste` | advanced: security/advanced |
| 10 | Size | `SettingsData.clipboardSize` | advanced: security/advanced |
| 11 | Remember type filter | `SettingsData.clipboardRememberTypeFilter` | advanced: security/advanced |
| 12 | Use overlay layer | `SettingsData.clipboardUseOverlayLayer` | advanced: security/advanced |
| 13 | Visible entry actions | `SettingsData.clipboardVisibleEntryActions` | custom: ClipboardSettings @ security (visible entry actions) |

### `compositor_layout` (CompositorService.displayName (e.g. Hyprland))

63 controls: 5 main, 35 advanced, 0 custom, 23 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Config include setup banner (fix missing dms/layout include) |  | dropped: compositor include banner; Archelon's hyprland.lua always loads the DMS-generated files |
| 2 | Xray conflict warning |  | dropped: xray conflict warning (xray dropped) |
| 3 | Gaps | `SettingsData.niriLayoutGapsOverride` | dropped: niri-only |
| 4 | Window gaps | `SettingsData.niriLayoutGapsOverride` | dropped: niri-only |
| 5 | Window radius (controlled by Interface style) |  | dropped: niri-only |
| 6 | Override border size | `SettingsData.niriLayoutBorderSize` | dropped: niri-only |
| 7 | Xray blur | `NiriService.layoutXrayEnabled (persisted in gen...` | dropped: niri-only |
| 8 | Bar xray / Frame xray (label follows SettingsData.frameEnabled) | `NiriService.layoutBarXrayEnabled` | dropped: niri-only |
| 9 | Show "config reloaded" toast | `SessionData.showConfigReloadToast` | dropped: niri/MangoWC-only |
| 10 | Close on window focus | `SettingsData.closeNiriOverviewOnWindowFocus` | dropped: niri-only |
| 11 | Layout | `SettingsData.hyprlandTilingLayout` | main: desktop (hyprlandTilingLayout) |
| 12 | Preserve split | `SettingsData.hyprlandDwindlePreserveSplit` | advanced: desktop/advanced |
| 13 | Smart split | `SettingsData.hyprlandDwindleSmartSplit` | advanced: desktop/advanced |
| 14 | Force split | `SettingsData.hyprlandDwindleForceSplit` | advanced: desktop/advanced |
| 15 | Master position | `SettingsData.hyprlandMasterOrientation` | advanced: desktop/advanced |
| 16 | New windows | `SettingsData.hyprlandMasterNewStatus` | advanced: desktop/advanced |
| 17 | New windows on top of the stack | `SettingsData.hyprlandMasterNewOnTop` | advanced: desktop/advanced |
| 18 | Master size | `SettingsData.hyprlandMasterSize` | advanced: desktop/advanced |
| 19 | Direction | `SettingsData.hyprlandScrollingDirection` | advanced: desktop/advanced |
| 20 | Column Width | `SettingsData.hyprlandScrollingColumnWidth` | advanced: desktop/advanced |
| 21 | Fullscreen single column | `SettingsData.hyprlandScrollingFullscreenOneColumn` | advanced: desktop/advanced |
| 22 | Follow focus | `SettingsData.hyprlandScrollingFollowFocus` | advanced: desktop/advanced |
| 23 | Gaps | `SettingsData.hyprlandLayoutGapsOverride` | main: desktop (hyprlandLayoutGapsOverride; off = -1; "Off (-2)" dropped, use 0) |
| 24 | Inner gaps | `SettingsData.hyprlandLayoutGapsOverride` | main: desktop (hyprlandLayoutGapsOverride) |
| 25 | Outer gaps | `SettingsData.hyprlandLayoutGapsOutOverride` | main: desktop (hyprlandLayoutGapsOutOverride) |
| 26 | Window radius (controlled by Interface style) |  | dropped: static note |
| 27 | Override border size | `SettingsData.hyprlandLayoutBorderSize` | main: desktop (hyprlandLayoutBorderSize; off = -1) |
| 28 | Resize on border | `SettingsData.hyprlandResizeOnBorder` | advanced: desktop/advanced (hyprlandResizeOnBorder, hyprlandBorderGrabArea) |
| 29 | Center dragged windows | `SettingsData.hyprlandDragCenterWindow` | advanced: desktop/advanced |
| 30 | Window opacity | `SettingsData.hyprlandWindowOpacity` | advanced: desktop/advanced |
| 31 | Xray blur | `HyprlandService.layoutXrayEnabled (persisted on...` | dropped: xray blur; stored only in the generated layout file, not a setting |
| 32 | Bar xray / Frame xray | `HyprlandService.layoutBarXrayEnabled (persisted...` | dropped: bar xray; stored only in the generated layout file |
| 33 | Blur | `SettingsData.hyprlandBlurVariant` | advanced: desktop/advanced |
| 34 | Blur follows opacity | `SettingsData.hyprlandBlurProportional` | advanced: desktop/advanced |
| 35 | Speed | `SettingsData.hyprlandBlurDropsSpeed` | advanced: desktop/advanced |
| 36 | Speed | `SettingsData.hyprlandBlurHeatShimmerSpeed` | advanced: desktop/advanced |
| 37 | Refraction | `SettingsData.hyprlandBlurRippleStrength` | advanced: desktop/advanced |
| 38 | Refraction | `SettingsData.hyprlandBlurWaterStrength` | advanced: desktop/advanced |
| 39 | Clarity | `SettingsData.hyprlandBlurAcrylicClarity` | advanced: desktop/advanced |
| 40 | Intensity | `SettingsData.hyprlandBlurAuroraIntensity` | advanced: desktop/advanced |
| 41 | Speed | `SettingsData.hyprlandBlurAuroraSpeed` | advanced: desktop/advanced |
| 42 | Intensity | `SettingsData.hyprlandBlurHazeIntensity` | advanced: desktop/advanced |
| 43 | Iridescence | `SettingsData.hyprlandBlurHazeIridescence` | advanced: desktop/advanced |
| 44 | Glow | `SettingsData.hyprlandGlowEnabled` | advanced: desktop/advanced (hyprlandGlowEnabled, hyprlandGlowRange) |
| 45 | Glow falloff | `SettingsData.hyprlandGlowRenderPower` | dropped: glow falloff; niche |
| 46 | Wobbly windows | `SettingsData.hyprlandWobbleEnabled` | advanced: desktop/advanced (hyprlandWobbleEnabled, hyprlandWobbleIntensity) |
| 47 | Wobble stiffness | `SettingsData.hyprlandWobbleStiffness` | dropped: wobble physics fine-tuning; niche |
| 48 | Wobble damping | `SettingsData.hyprlandWobbleDamping` | dropped: wobble physics fine-tuning; niche |
| 49 | Wobble mass | `SettingsData.hyprlandWobbleMass` | dropped: wobble physics fine-tuning; niche |
| 50 | Wobble mesh | `SettingsData.hyprlandWobbleMesh` | dropped: wobble physics fine-tuning; niche |
| 51 | Motion blur | `SettingsData.hyprlandMotionBlurEnabled` | advanced: desktop/advanced (hyprlandMotionBlurEnabled, hyprlandMotionBlurSamples) |
| 52 | Background blur | `SettingsData.hyprlandGroupbarBlur` | advanced: desktop/advanced |
| 53 | Title padding | `SettingsData.hyprlandGroupbarTextPadding` | advanced: desktop/advanced |
| 54 | Middle click closes | `SettingsData.hyprlandGroupbarMiddleClickClose` | advanced: desktop/advanced |
| 55 | Hide with one window | `SettingsData.hyprlandGroupbarDisableWhenOnly` | advanced: desktop/advanced |
| 56 | Workspace back and forth | `SettingsData.hyprlandWorkspaceBackAndForth` | advanced: desktop/advanced |
| 57 | Keep fullscreen on close | `SettingsData.hyprlandExitWindowRetainsFullscreen` | advanced: desktop/advanced |
| 58 | System bell | `SettingsData.hyprlandBellSound` | advanced: desktop/advanced |
| 59 | Gaps | `SettingsData.mangoLayoutGapsOverride` | dropped: MangoWC-only |
| 60 | Inner gaps | `SettingsData.mangoLayoutGapsOverride` | dropped: MangoWC-only |
| 61 | Outer gaps | `SettingsData.mangoLayoutGapsOutOverride` | dropped: MangoWC-only |
| 62 | Window radius (controlled by Interface style) |  | dropped: MangoWC-only |
| 63 | Override border size | `SettingsData.mangoLayoutBorderSize` | dropped: MangoWC-only |

### `window_rules` (Window rules)

6 controls: 0 main, 0 advanced, 5 custom, 1 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Define rules for window behavior. Saves to %1 (dms/windowrules.lua ... |  | custom: WindowRules @ desktop |
| 2 | Create rule for: (select an open window) |  | custom: WindowRules @ desktop |
| 3 | Include setup banner |  | dropped: compositor include banner; Archelon's hyprland.lua always loads the DMS-generated files |
| 4 | DMS rules list (drag reorder, edit, delete, action chips) | `compositor file dms/windowrules (via dms CLI), ...` | custom: WindowRules @ desktop |
| 5 | Read-only rules from user compositor config (expand for match/actio... |  | custom: WindowRules @ desktop |
| 6 | Add window rule |  | custom: WindowRules @ desktop |

### `updater` (Software updates)

29 controls: 1 main, 7 advanced, 5 custom, 16 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Release hero (Archelon OS version from /etc/os-release VERSION=, ca... |  | custom: UpdateStatus @ system (version hero) |
| 2 | Status headline (Archelon <latest> is out / N new changes / N fixes... |  | custom: UpdateStatus @ system |
| 3 | Check for updates (refresh icon, visible when needed) |  | custom: UpdateStatus @ system |
| 4 | Update / Check for updates |  | custom: UpdateStatus @ system |
| 5 | Release notes |  | custom: UpdateStatus @ system |
| 6 | Update automatically |  | main: system (cmd:autoUpdate) |
| 7 | Update count / Up to date / No supported package manager found. (su... |  | dropped: DMS package-upgrade UI; Archelon upgrades packages through archelon-update (UpdateStatus); the bar's update widget remains |
| 8 | Package list (name, repo · fromVersion → toVersion, capped at 60) w... |  | dropped: DMS package-upgrade UI; Archelon upgrades packages through archelon-update (UpdateStatus); the bar's update widget remains |
| 9 | Upgrading... / Show window |  | dropped: DMS package-upgrade UI; Archelon upgrades packages through archelon-update (UpdateStatus); the bar's update widget remains |
| 10 | Upgrade log tail (last 20 lines) |  | dropped: DMS package-upgrade UI; Archelon upgrades packages through archelon-update (UpdateStatus); the bar's update widget remains |
| 11 | Failed: <errorMessage> (subtitle errorHint) / Open in terminal |  | dropped: DMS package-upgrade UI; Archelon upgrades packages through archelon-update (UpdateStatus); the bar's update widget remains |
| 12 | Primary action (label/icon switch on state) |  | dropped: DMS package-upgrade UI; Archelon upgrades packages through archelon-update (UpdateStatus); the bar's update widget remains |
| 13 | Check interval | `SettingsData.updaterIntervalSeconds` | advanced: system/advanced (after applyUpdaterInterval) |
| 14 | Custom interval in minutes (minimum 5) | `SettingsData.updaterIntervalSeconds` | dropped: custom check interval; presets kept |
| 15 | Check on startup | `SettingsData.updaterCheckOnStart` | advanced: system/advanced |
| 16 | Pause checks on battery | `SettingsData.updaterPauseOnBattery` | advanced: system/advanced |
| 17 | Notify me on new updates | `SettingsData.updaterNotify` | advanced: system/advanced |
| 18 | Notify at most | `SettingsData.updaterNotifyMinSeconds` | advanced: system/advanced |
| 19 | Include Flatpak updates | `SettingsData.updaterIncludeFlatpak` | advanced: system/advanced |
| 20 | Include AUR updates | `SettingsData.updaterAllowAUR` | advanced: system/advanced |
| 21 | Reopen panel after update | `SettingsData.updaterReopenAfterUpgrade` | dropped: DMS upgrade-in-terminal option; upgrades go through archelon-update |
| 22 | Show upgrade in a window | `SettingsData.updaterUpgradeInWindow` | dropped: DMS upgrade window option; upgrades go through archelon-update |
| 23 | Terminal (TerminalPickerRow) | `SessionData.terminalOverride` | dropped: duplicate of launcher#33 (terminal → DefaultApps) |
| 24 | Name (add ignored package) + add button | `SettingsData.updaterIgnoredPackages` | dropped: ignored-package list for the DMS updater; niche |
| 25 | Ignored package rows with Stop ignoring (delete) | `SettingsData.updaterIgnoredPackages` | dropped: ignored-package list for the DMS updater; niche |
| 26 | Use custom command | `SettingsData.updaterUseCustomCommand` | dropped: custom update command; developer-only |
| 27 | Note: Custom command and terminal params are split on whitespace; p... |  | dropped: custom update command; developer-only |
| 28 | Custom update command | `SettingsData.updaterCustomCommand` | dropped: custom update command; developer-only |
| 29 | Terminal additional parameters | `SettingsData.updaterTerminalAdditionalParams` | dropped: custom update command; developer-only |

### `updater_changelog` (Release notes)

4 controls: 0 main, 0 advanced, 0 custom, 4 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Release notes are unavailable + Retry |  | dropped: upstream DMS changelog feed (Archelon release notes are in UpdateStatus) |
| 2 | View on GitHub |  | dropped: upstream DMS changelog feed (Archelon release notes are in UpdateStatus) |
| 3 | Release version chips (v<version>) |  | dropped: upstream DMS changelog feed (Archelon release notes are in UpdateStatus) |
| 4 | ReleaseNotesCard (selected release) |  | dropped: upstream DMS changelog feed (Archelon release notes are in UpdateStatus) |

### `multiplexers` (Multiplexers)

4 controls: 0 main, 4 advanced, 0 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Type | `SettingsData.muxType` | advanced: beacon/advanced (terminal sessions) |
| 2 | Use custom command | `SettingsData.muxUseCustomCommand` | advanced: beacon/advanced (terminal sessions) |
| 3 | Custom command | `SettingsData.muxCustomCommand` | advanced: beacon/advanced (terminal sessions) |
| 4 | Pattern | `SettingsData.muxSessionFilter` | advanced: beacon/advanced (terminal sessions) |

### `printers` (Printers)

26 controls: 0 main, 0 advanced, 26 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Status (Available/Unavailable) |  | custom: Printers @ system |
| 2 | Printers (count) |  | custom: Printers @ system |
| 3 | Total jobs |  | custom: Printers @ system |
| 4 | Cancel (close form) |  | custom: Printers @ system |
| 5 | Discover devices / Add by address |  | custom: Printers @ system |
| 6 | Device (fuzzy dropdown + refresh) |  | custom: Printers @ system |
| 7 | Host |  | custom: Printers @ system |
| 8 | Port |  | custom: Printers @ system |
| 9 | Protocol |  | custom: Printers @ system |
| 10 | Test connection (shows Printer reachable / Connection failed) |  | custom: Printers @ system |
| 11 | Driver (fuzzy dropdown, ★ suggested + refresh) |  | custom: Printers @ system |
| 12 | Name |  | custom: Printers @ system |
| 13 | Location |  | custom: Printers @ system |
| 14 | Description |  | custom: Printers @ system |
| 15 | Create printer |  | custom: Printers @ system |
| 16 | Refresh |  | custom: Printers @ system |
| 17 | Printer rows (state, jobs badge, select, expand, delete with confirm) |  | custom: Printers @ system |
| 18 | Expanded printer: detail chips (State, Reason, Model, Location, Acc... |  | custom: Printers @ system |
| 19 | Pause / Resume |  | custom: Printers @ system |
| 20 | Test page |  | custom: Printers @ system |
| 21 | Reject jobs / Accept jobs |  | custom: Printers @ system |
| 22 | Jobs: Clear All (confirm) |  | custom: Printers @ system |
| 23 | Job rows: pause / retry / cancel |  | custom: Printers @ system |
| 24 | Refresh |  | custom: Printers @ system |
| 25 | Class rows (name, member count, delete with confirm) |  | custom: Printers @ system |
| 26 | Add printer |  | custom: Printers @ system |

### `plugins` (Plugins)

23 controls: 0 main, 0 advanced, 23 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Plugin manager unavailable (DMS_SOCKET not set) |  | custom: PluginList @ beacon |
| 2 | Incompatible plugins loaded |  | custom: PluginList @ beacon |
| 3 | Plugin updates dialog (PluginUpdatesDialog: per-plugin Update, Upda... |  | custom: PluginList @ beacon |
| 4 | Update All (N) / Check for updates |  | custom: PluginList @ beacon |
| 5 | Check for updates (icon) |  | custom: PluginList @ beacon |
| 6 | Manage Registries |  | custom: PluginList @ beacon |
| 7 | Error text |  | custom: PluginList @ beacon |
| 8 | <name> uninstalled / Undo |  | custom: PluginList @ beacon |
| 9 | Browse |  | custom: PluginList @ beacon |
| 10 | Manage Registries |  | custom: PluginList @ beacon |
| 11 | Search plugins... |  | custom: PluginList @ beacon |
| 12 | Filter | `CacheData.pluginViewFilter` | custom: PluginList @ beacon |
| 13 | Sort by (+ Ascending/Descending) | `CacheData.pluginViewSort` | custom: PluginList @ beacon |
| 14 | Plugin card grid (icon, name, version badge, author, description, e... |  | custom: PluginList @ beacon |
| 15 | Browse (FAB) |  | custom: PluginList @ beacon |
| 16 | Search plugins... |  | custom: PluginList @ beacon |
| 17 | Third-party plugins (with warning confirm) | `SessionData.showThirdPartyPlugins` | custom: PluginList @ beacon |
| 18 | Sort chips | `SessionData.pluginBrowserSortMode` | custom: PluginList @ beacon |
| 19 | Hide installed | `SessionData.pluginBrowserHideInstalled` | custom: PluginList @ beacon |
| 20 | Installed first | `SessionData.pluginBrowserInstalledFirst` | custom: PluginList @ beacon |
| 21 | Quick filters (Works here, New & updated, Official, ...) and type c... |  | custom: PluginList @ beacon |
| 22 | Category filter dropdown |  | custom: PluginList @ beacon |
| 23 | Discover shelves + plugin cards (install, upvote, details with capa... |  | custom: PluginList @ beacon |

### `plugins_manage` (Manage Registries)

7 controls: 0 main, 0 advanced, 7 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Plugin directory path |  | custom: PluginList @ beacon (registries, plugin folder) |
| 2 | Open folder / Create folder |  | custom: PluginList @ beacon (registries, plugin folder) |
| 3 | Scan |  | custom: PluginList @ beacon (registries, plugin folder) |
| 4 | Error / Retry |  | custom: PluginList @ beacon (registries, plugin folder) |
| 5 | Registry rows (name, url, official badge, remove) |  | custom: PluginList @ beacon (registries, plugin folder) |
| 6 | Name |  | custom: PluginList @ beacon (registries, plugin folder) |
| 7 | URL + Add |  | custom: PluginList @ beacon (registries, plugin folder) |

### `plugin:<id>` (plugin.name || pluginId (dynamic))

11 controls: 0 main, 0 advanced, 11 custom, 0 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | <plugin name> enable toggle |  | custom: PluginList @ beacon (per-plugin page) |
| 2 | Requires DMS <version> |  | custom: PluginList @ beacon (per-plugin page) |
| 3 | Plugin not found: <id> |  | custom: PluginList @ beacon (per-plugin page) |
| 4 | Desktop widgets (nav) |  | custom: PluginList @ beacon (per-plugin page) |
| 5 | Plugin-provided settings component | `SettingsData.pluginSettings[pluginId]` | custom: PluginList @ beacon (per-plugin page) |
| 6 | version · author / description |  | custom: PluginList @ beacon (per-plugin page) |
| 7 | Plugin Source Code |  | custom: PluginList @ beacon (per-plugin page) |
| 8 | Permissions badges |  | custom: PluginList @ beacon (per-plugin page) |
| 9 | Update plugin (confirm) |  | custom: PluginList @ beacon (per-plugin page) |
| 10 | Reload plugin |  | custom: PluginList @ beacon (per-plugin page) |
| 11 | Uninstall plugin (confirm) |  | custom: PluginList @ beacon (per-plugin page) |

### `about` (About)

17 controls: 0 main, 2 advanced, 4 custom, 11 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | ReleaseHero (Archelon version from /etc/os-release) |  | custom: About @ system |
| 2 | Support the upstream developers |  | dropped: upstream link/branding (ko-fi) |
| 3 | Archelon Shell is the Archelon desktop ... Based on Dux Modular She... |  | custom: About @ system (rewritten for Archelon) |
| 4 | Docs |  | dropped: upstream link/branding (docs) |
| 5 | Plugins |  | dropped: upstream link/branding (plugin site) |
| 6 | GitHub |  | dropped: upstream link/branding (GitHub) |
| 7 | Compositor website (per CompositorService.isHyprland/isSway/isScrol... |  | dropped: upstream link/branding (community links) |
| 8 | niri/dux Discord |  | dropped: upstream link/branding (community links) |
| 9 | Compositor Discord (Hyprland/mangowc) |  | dropped: upstream link/branding (community links) |
| 10 | niri Matrix chat |  | dropped: upstream link/branding (community links) |
| 11 | r/niri subreddit |  | dropped: upstream link/branding (community links) |
| 12 | LabWC IRC channel |  | dropped: upstream link/branding (community links) |
| 13 | Version / API / Status / Capabilities |  | custom: About @ system (backend version) |
| 14 | Software updates (hint: dms version text) |  | dropped: navigation row; the new sections link directly |
| 15 | Show welcome |  | dropped: the upstream welcome tour (Modals/Greeter) is gone |
| 16 | System check |  | dropped: it opened the upstream welcome tour |
| 17 | MIT License link |  | custom: About @ system (licence) |

### `sound_media` (Sound & media)

3 controls: 0 main, 0 advanced, 0 custom, 3 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Audio |  | dropped: navigation-only hub; replaced by the section list |
| 2 | Sounds |  | dropped: navigation-only hub; replaced by the section list |
| 3 | Media player |  | dropped: navigation-only hub; replaced by the section list |

### `displays` (Displays)

3 controls: 0 main, 0 advanced, 0 custom, 3 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Configuration |  | dropped: navigation-only hub; replaced by the section list |
| 2 | Gamma control |  | dropped: navigation-only hub; replaced by the section list |
| 3 | Display assignment |  | dropped: navigation-only hub; replaced by the section list |

### `input` (Input)

3 controls: 0 main, 0 advanced, 0 custom, 3 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Keyboard shortcuts |  | dropped: navigation-only hub; replaced by the section list |
| 2 | Keyboard |  | dropped: navigation-only hub; replaced by the section list |
| 3 | Mouse & touchpad |  | dropped: navigation-only hub; replaced by the section list |

### `power_battery` (Power & battery)

2 controls: 0 main, 0 advanced, 0 custom, 2 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Power & sleep |  | dropped: navigation-only hub; replaced by the section list |
| 2 | Battery |  | dropped: navigation-only hub; replaced by the section list |

### `network` (Network)

5 controls: 0 main, 0 advanced, 0 custom, 5 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Wi-Fi |  | dropped: navigation-only hub; replaced by the section list |
| 2 | Ethernet |  | dropped: navigation-only hub; replaced by the section list |
| 3 | VPN |  | dropped: navigation-only hub; replaced by the section list |
| 4 | Cellular |  | dropped: navigation-only hub; replaced by the section list |
| 5 | Status |  | dropped: navigation-only hub; replaced by the section list |

### `security_accounts` (Security)

2 controls: 0 main, 0 advanced, 0 custom, 2 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Lock screen |  | dropped: navigation-only hub; replaced by the section list |
| 2 | Greeter |  | dropped: navigation-only hub; replaced by the section list |

### `applications` (Applications)

4 controls: 0 main, 0 advanced, 0 custom, 4 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Default apps |  | dropped: navigation-only hub; replaced by the section list |
| 2 | Autostart apps |  | dropped: navigation-only hub; replaced by the section list |
| 3 | Window rules |  | dropped: navigation-only hub; replaced by the section list |
| 4 | Running apps |  | dropped: navigation-only hub; replaced by the section list |

### `date_time_region` (Date, time & region)

3 controls: 0 main, 0 advanced, 0 custom, 3 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Time & weather |  | dropped: navigation-only hub; replaced by the section list |
| 2 | Weather |  | dropped: navigation-only hub; replaced by the section list |
| 3 | Locale |  | dropped: navigation-only hub; replaced by the section list |

### `system` (System & integrations)

5 controls: 0 main, 0 advanced, 0 custom, 5 dropped.

| # | Old control | Key | Where it went |
|---|---|---|---|
| 1 | Software updates |  | dropped: navigation-only hub; replaced by the section list |
| 2 | Clipboard |  | dropped: navigation-only hub; replaced by the section list |
| 3 | <CompositorService.displayName> |  | dropped: navigation-only hub; replaced by the section list |
| 4 | Multiplexers |  | dropped: navigation-only hub; replaced by the section list |
| 5 | Printers |  | dropped: navigation-only hub; replaced by the section list |

There is one look (Archelon's): the Look choice and the LookPresets component were removed;
`archelon-style` only puts that look back.
