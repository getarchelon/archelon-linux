.pragma library

// Archelon Settings: every section and its rows. The format is in SCHEMA.md; where each
// control of the old Settings window went is in MAPPING.md.
//
// Row extensions used here beyond SCHEMA.md (see MAPPING.md, "Notes for the renderer"):
//   slider.scale     the slider shows stored value x scale and writes shown / scale
//                    (stored 0..1 fractions shown as 0..100 %)
//   slider.offValue  the stored value that means "not set / automatic" (e.g. -1); the row
//                    shows an on/off switch beside the slider, off writes offValue, on writes
//                    slider.fallback (or min). offLabel names the off state (default "Auto").
//   choice values that are not in options (a custom value set elsewhere) show as the raw value.

var IDLE_TIMES = [[0, "Never"], [15, "15 seconds"], [30, "30 seconds"], [60, "1 minute"], [120, "2 minutes"],
                  [180, "3 minutes"], [300, "5 minutes"], [600, "10 minutes"], [900, "15 minutes"],
                  [1200, "20 minutes"], [1800, "30 minutes"], [3600, "1 hour"], [5400, "1.5 hours"],
                  [7200, "2 hours"], [10800, "3 hours"]];

var GRACE_TIMES = [[1, "1 second"], [2, "2 seconds"], [3, "3 seconds"], [4, "4 seconds"], [5, "5 seconds"],
                   [10, "10 seconds"], [15, "15 seconds"], [20, "20 seconds"], [30, "30 seconds"]];

var NOTIFY_TIMEOUTS = [[0, "Never"], [1000, "1 second"], [3000, "3 seconds"], [5000, "5 seconds"],
                       [8000, "8 seconds"], [10000, "10 seconds"], [15000, "15 seconds"], [30000, "30 seconds"],
                       [60000, "1 minute"], [120000, "2 minutes"], [300000, "5 minutes"], [600000, "10 minutes"]];

var ALERT_STYLES = [[0, "Toast"], [1, "Notification"]];

var POWER_PROFILES = [["", "Don't change"], ["0", "Power saver"], ["1", "Balanced"], ["2", "Performance"]];

var SUSPEND_BEHAVIOURS = [[0, "Sleep"], [1, "Hibernate"], [2, "Sleep, then hibernate"]];

var DATE_FORMATS = [["", "System default"], ["ddd d", "Mon 5"], ["ddd MMM d", "Mon Jan 5"], ["MMM d", "Jan 5"],
                    ["M/d", "1/5"], ["d/M", "5/1"], ["ddd d MMM yyyy", "Mon 5 Jan 2026"],
                    ["yyyy-MM-dd", "2026-01-05"], ["dddd, MMMM d", "Monday, January 5"]];

// The screen spots the shell's popups can take (SettingsData.Position).
var SCREEN_SPOTS = [[2, "Top left"], [4, "Top centre"], [0, "Top right"], [6, "Left centre"],
                    [7, "Right centre"], [1, "Bottom left"], [5, "Bottom centre"], [3, "Bottom right"]];

var OUTLINE_COLOURS = [["surfaceText", "Text"], ["secondary", "Secondary"], ["primary", "Accent"]];

var SECTIONS = [

    // ── Wi-Fi & Network ────────────────────────────────────────────────────────────────
    {
        id: "network", title: "Wi-Fi & Network", icon: "wifi",
        blurb: "Wi-Fi, wired connections and VPN",
        rows: [
            { group: "Wi-Fi" },
            { custom: "WifiList", keywords: ["wireless", "wlan", "hidden network", "password", "internet"] },
            { group: "Ethernet" },
            { custom: "EthernetList", keywords: ["wired", "cable", "lan"] },
            { group: "VPN" },
            { custom: "VpnList", keywords: ["wireguard", "openvpn", "tunnel"] },
            { page: "advanced", label: "Hotspot, mobile data and more", icon: "tune" }
        ],
        pages: {
            advanced: {
                title: "Advanced",
                rows: [
                    { group: "Hotspot" },
                    { custom: "WifiList", show: "hotspot", keywords: ["tethering", "share connection", "access point"] },
                    { group: "Mobile data" },
                    { custom: "CellularList", keywords: ["cellular", "modem", "wwan", "lte", "5g", "sim"] },
                    { group: "Connection" },
                    { choice: "cmd:networkPreference", label: "Prefer",
                      options: [["auto", "Automatic"], ["ethernet", "Ethernet"], ["wifi", "Wi-Fi"], ["cellular", "Mobile data"]],
                      hint: "Which connection to use when several are available" }
                ]
            }
        }
    },

    // ── Bluetooth ──────────────────────────────────────────────────────────────────────
    {
        id: "bluetooth", title: "Bluetooth", icon: "bluetooth",
        blurb: "Pair headphones, keyboards and other devices",
        rows: [
            { custom: "BluetoothDevices", keywords: ["pair", "headphones", "earbuds", "speaker", "controller"] },
        ]
    },

    // ── Sound ──────────────────────────────────────────────────────────────────────────
    {
        id: "sound", title: "Sound", icon: "volume_up",
        blurb: "Speakers, microphones and the sounds Archelon makes",
        rows: [
            { group: "Output" },
            { custom: "AudioDevices", kind: "output", keywords: ["speakers", "headphones", "volume", "audio device", "rename", "max volume"] },
            { toggle: "audioMono", label: "Mono audio", hint: "Play the same sound in both ears",
              after: "applyMonoAudio", keywords: ["accessibility", "single channel"] },
            { group: "Input" },
            { custom: "AudioDevices", kind: "input", keywords: ["microphone", "mic", "input volume"] },
            { group: "System sounds" },
            { toggle: "soundsEnabled", label: "System sounds", keywords: ["beep", "alerts", "sound effects"] },
            { toggle: "soundNewNotification", label: "New notification", when: "soundsEnabled" },
            { toggle: "soundVolumeChanged", label: "Volume changed", when: "soundsEnabled" },
            { toggle: "soundPluggedIn", label: "Charger plugged in", when: "cmd:hasBattery" },
            { toggle: "soundLogin", label: "Log in", when: "soundsEnabled" },
            { toggle: "muteSoundsWhenMediaPlaying", label: "Quiet while media plays", when: "soundsEnabled" },
            { page: "advanced", label: "Volume step and virtual devices", icon: "tune" }
        ],
        pages: {
            advanced: {
                title: "Advanced",
                rows: [
                    { group: "Devices" },
                    { toggle: "audioShowStreamDevices", label: "Show virtual devices", hint: "Loopbacks, sinks made by apps" },
                    { group: "Media player" },
                    { slider: "audioWheelScrollAmount", label: "Volume step", min: 1, max: 25, step: 1, unit: "%",
                      hint: "How much one scroll or key press changes the volume" },
                ]
            }
        }
    },

    // ── Displays ───────────────────────────────────────────────────────────────────────
    {
        id: "displays", title: "Displays", icon: "monitor",
        blurb: "Arrange screens, resolution, scale and night light",
        rows: [
            { custom: "DisplayArrangement", keywords: ["monitor", "resolution", "refresh rate", "scale", "rotate", "mirror", "hdr", "vrr", "profiles", "icc"] },
            { group: "Night light" },
            { custom: "NightLight", keywords: ["night light", "blue light", "night mode", "warm", "colour temperature", "redshift", "gamma"] },
            { page: "advanced", label: "Night light and arranging screens", icon: "tune" }
        ],
        pages: {
            advanced: {
                title: "Advanced",
                rows: [
                    { group: "Night light" },
                    { toggle: "nightModeExcludeFullscreen", label: "Pause for fullscreen windows", keywords: ["games", "video"] },
                    { group: "Arrangement" },
                    { toggle: "displaySnapToEdge", label: "Snap screens together while arranging" },
                ]
            }
        }
    },

    // ── Appearance ─────────────────────────────────────────────────────────────────────
    {
        id: "appearance", title: "Appearance", icon: "palette",
        blurb: "Your colour, light and dark, the wallpaper and text size",
        rows: [
            { group: "Colour" },
            { custom: "ThemeColours", keywords: ["accent", "color", "theme", "archelon-theme", "from wallpaper"] },
            { choice: "cmd:mode", label: "Mode", options: [["dark", "Dark"], ["light", "Light"]],
              keywords: ["dark mode", "light mode"] },
            { group: "Wallpaper" },
            { custom: "WallpaperPicker", keywords: ["background", "desktop picture"] },
            { choice: "wallpaperFillMode", label: "Fit",
              options: [["Fill", "Fill"], ["Fit", "Fit"], ["Stretch", "Stretch"], ["Pad", "Centre"], ["Tile", "Tile"],
                        ["TileVertically", "Tile vertically"], ["TileHorizontally", "Tile horizontally"], ["Scrolling", "Scroll with workspaces"]] },
            { toggle: "session:wallpaperCyclingEnabled", label: "Change wallpaper automatically", keywords: ["slideshow", "cycle", "rotate"] },
            { choice: "session:wallpaperCyclingInterval", label: "Every", when: "session:wallpaperCyclingEnabled",
              options: [[30, "30 seconds"], [60, "1 minute"], [300, "5 minutes"], [900, "15 minutes"], [1800, "30 minutes"],
                        [3600, "1 hour"], [7200, "2 hours"], [10800, "3 hours"], [21600, "6 hours"], [43200, "12 hours"]] },
            { action: "Next wallpaper", call: "nextWallpaper", icon: "skip_next", when: "session:wallpaperCyclingEnabled" },
            { group: "Text" },
            { slider: "fontScale", label: "Text size", min: 75, max: 150, step: 5, unit: "%", scale: 100, keywords: ["font size", "zoom", "bigger text"] },
            { group: "Motion" },
            { toggle: "reduceMotion", label: "Reduce motion", keywords: ["accessibility", "animations off"] },
            { page: "advanced", label: "Dark mode schedule and changing wallpapers", icon: "tune" }
        ],
        pages: {
            advanced: {
                title: "Advanced",
                rows: [
                    { group: "Dark mode schedule" },
                    { toggle: "session:themeModeAutoEnabled", label: "Switch between light and dark automatically",
                      keywords: ["sunset", "schedule", "auto dark mode"] },
                    { choice: "session:themeModeAutoMode", label: "Schedule", options: [["time", "At set times"], ["location", "Sunset to sunrise"]],
                      when: "session:themeModeAutoEnabled" },
                    { toggle: "session:themeModeShareGammaSettings", label: "Use the night light schedule",
                      when: "session:themeModeAutoEnabled" },
                    { slider: "session:themeModeStartHour", label: "Dark from (hour)", min: 0, max: 23,
                      when: "!session:themeModeShareGammaSettings" },
                    { slider: "session:themeModeStartMinute", label: "Dark from (minute)", min: 0, max: 59, step: 5,
                      when: "!session:themeModeShareGammaSettings" },
                    { slider: "session:themeModeEndHour", label: "Light from (hour)", min: 0, max: 23,
                      when: "!session:themeModeShareGammaSettings" },
                    { slider: "session:themeModeEndMinute", label: "Light from (minute)", min: 0, max: 59, step: 5,
                      when: "!session:themeModeShareGammaSettings" },

                    { group: "Wallpaper" },
                    { toggle: "session:perModeWallpaper", label: "Different wallpaper for light and dark" },
                    { toggle: "session:perMonitorWallpaper", label: "Different wallpaper on each screen", keywords: ["multi monitor"] },
                    { choice: "session:wallpaperCyclingMode", label: "Change", options: [["interval", "Every so often"], ["time", "Once a day"]],
                      when: "session:wallpaperCyclingEnabled" },
                    { text: "session:wallpaperCyclingTime", label: "Daily at", placeholder: "06:00", when: "session:wallpaperCyclingMode=time" },
                    { toggle: "session:wallpaperCyclingRandom", label: "Random order", when: "session:wallpaperCyclingEnabled" },
                    { toggle: "session:wallpaperCyclingRecursive", label: "Include subfolders", when: "session:wallpaperCyclingEnabled" },
                    { toggle: "session:wallpaperCyclingVideoEnd", label: "Change when a video wallpaper ends", when: "session:wallpaperCyclingEnabled" },





                ]
            }
        }
    },

    // ── Desktop ────────────────────────────────────────────────────────────────────────
    {
        id: "desktop", title: "Desktop", icon: "desktop_windows",
        blurb: "The bar, desktop widgets, windows and window rules",
        rows: [
            { group: "Bar" },
            // Archelon Bar reads only these (Modules/ArchelonBar/SPEC.md, "Configuration").
            { toggle: "bar:visible", label: "Show the bar", hint: "Off hides it until you turn it back on" },
            { toggle: "bar:autoHide", label: "Hide automatically", keywords: ["auto-hide", "autohide"] },
            { custom: "BarWidgets", keywords: ["bar widgets", "clock", "workspaces", "tray", "battery", "add widget"] },
            { group: "Desktop widgets" },
            { custom: "DesktopWidgets", keywords: ["clock on desktop", "system monitor", "widgets"] },
            { group: "Windows" },
            { choice: "hyprlandTilingLayout", label: "Tiling",
              options: [["", "System default"], ["dwindle", "Dwindle"], ["master", "Master and stack"], ["scrolling", "Scrolling"]],
              keywords: ["layout", "tiling", "dwindle", "master"] },
            { group: "Window rules" },
            { custom: "WindowRules", keywords: ["float", "opacity", "workspace rule", "always on top"] },
            { page: "advanced", label: "Tiling details and window groups", icon: "tune" }
        ],
        pages: {
            advanced: {
                title: "Advanced",
                rows: [
                    { group: "Tiling" },
                    { toggle: "hyprlandDwindlePreserveSplit", label: "Keep split direction", when: "hyprlandTilingLayout=dwindle" },
                    { toggle: "hyprlandDwindleSmartSplit", label: "Split towards the pointer", when: "hyprlandTilingLayout=dwindle" },
                    { choice: "hyprlandDwindleForceSplit", label: "New windows go", when: "hyprlandTilingLayout=dwindle",
                      options: [[0, "Where the pointer is"], [1, "Left or top"], [2, "Right or bottom"]] },
                    { choice: "hyprlandMasterOrientation", label: "Main window on the", when: "hyprlandTilingLayout=master",
                      options: [["left", "Left"], ["right", "Right"], ["top", "Top"], ["bottom", "Bottom"], ["center", "Centre"]] },
                    { choice: "hyprlandMasterNewStatus", label: "New windows become", when: "hyprlandTilingLayout=master",
                      options: [["slave", "Part of the stack"], ["master", "The main window"], ["inherit", "Like the focused one"]] },
                    { toggle: "hyprlandMasterNewOnTop", label: "New windows on top of the stack", when: "hyprlandTilingLayout=master" },
                    { slider: "hyprlandMasterSize", label: "Main window size", min: 10, max: 90, unit: "%", when: "hyprlandTilingLayout=master" },
                    { choice: "hyprlandScrollingDirection", label: "Windows open to the", when: "hyprlandTilingLayout=scrolling",
                      options: [["right", "Right"], ["left", "Left"], ["down", "Bottom"], ["up", "Top"]] },
                    { slider: "hyprlandScrollingColumnWidth", label: "Column width", min: 10, max: 100, unit: "%", when: "hyprlandTilingLayout=scrolling" },
                    { toggle: "hyprlandScrollingFullscreenOneColumn", label: "A lone column fills the screen", when: "hyprlandTilingLayout=scrolling" },
                    { choice: "hyprlandScrollingFollowFocus", label: "Scroll to the focused window", when: "hyprlandTilingLayout=scrolling",
                      options: [[1, "Always"], [2, "Not when clicked"], [0, "Never"]] },

                    { group: "Windows" },
                    { toggle: "hyprlandResizeOnBorder", label: "Resize by dragging the border" },
                    { toggle: "hyprlandDragCenterWindow", label: "Centre windows you drag out of tiling" },
                    { choice: "hyprlandWorkspaceBackAndForth", label: "Pressing the current workspace again",
                      options: [[0, "Does nothing"], [1, "Goes back (all screens)"], [2, "Goes back (per screen)"]] },
                    { choice: "hyprlandExitWindowRetainsFullscreen", label: "Stay fullscreen when a window closes",
                      options: [[0, "Off"], [1, "On"], [2, "Only in groups"], [3, "Only outside groups"]] },
                    { choice: "hyprlandBellSound", label: "Terminal bell", options: [["default", "Play a sound"], ["", "Silent"]] },

                    { group: "Window groups" },
                    { toggle: "hyprlandGroupbarMiddleClickClose", label: "Middle click closes a tab" },
                    { toggle: "hyprlandGroupbarDisableWhenOnly", label: "Hide tabs with one window" },


                    { group: "Desktop" },
                    { choice: "desktopContextMenu", label: "Right-click menu on the desktop",
                      options: [["auto", "Automatic"], ["on", "On"], ["off", "Off"]] }
                ]
            }
        }
    },

    // ── Notifications ──────────────────────────────────────────────────────────────────
    {
        id: "notifications", title: "Notifications", icon: "notifications",
        blurb: "Popups, do not disturb and rules",
        rows: [
            { group: "Do not disturb" },
            { toggle: "session:doNotDisturb", label: "Do not disturb", after: "setDoNotDisturb",
              keywords: ["dnd", "quiet", "focus", "silence", "mute notifications"] },
            { toggle: "notificationDndWhileScreenSharing", label: "Turn on while sharing the screen", keywords: ["dnd", "screencast", "presenting"] },
            { toggle: "notificationDndAllowCritical", label: "Let urgent notifications through", keywords: ["dnd", "critical"] },
            { group: "Popups" },
            { choice: "notificationPopupPosition", label: "Position",
              options: [[0, "Top right"], [-1, "Top centre"], [2, "Top left"], [3, "Bottom right"], [5, "Bottom centre"], [1, "Bottom left"]],
              after: "testNotification" },
            { choice: "notificationTimeoutNormal", label: "Dismiss after", options: NOTIFY_TIMEOUTS, keywords: ["timeout", "duration"] },
            { toggle: "notificationPopupPrivacyMode", label: "Hide message text in popups", keywords: ["privacy"] },
            { action: "Send a test notification", call: "testNotification", icon: "send" },
            { group: "History" },
            { toggle: "notificationHistoryEnabled", label: "Keep notification history" },
            { choice: "notificationHistoryMaxAgeDays", label: "Keep for", when: "notificationHistoryEnabled",
              options: [[0, "Forever"], [1, "1 day"], [3, "3 days"], [7, "7 days"], [14, "14 days"], [30, "30 days"]] },
            { group: "Rules" },
            { custom: "NotificationRules", keywords: ["mute app", "block notifications", "allow in dnd", "filter"] },
            { group: "On-screen indicators" },
            { page: "advanced", label: "Timeouts and history", icon: "tune" }
        ],
        pages: {
            advanced: {
                title: "Advanced",
                rows: [
                    { group: "Popups" },
                    { toggle: "notificationFocusedMonitor", label: "Only on the screen you're using", keywords: ["monitor", "display"] },
                    { toggle: "notificationOverlayEnabled", label: "Show over fullscreen apps" },
                    { toggle: "notificationDedupeEnabled", label: "Merge repeated notifications", keywords: ["duplicates"] },
                    { toggle: "notificationPopupBodyInvokesAction", label: "Clicking a notification opens it" },
                    { group: "Timeouts" },
                    { choice: "notificationTimeoutLow", label: "Low priority", options: NOTIFY_TIMEOUTS },
                    { choice: "notificationTimeoutCritical", label: "Urgent", options: NOTIFY_TIMEOUTS },
                    { toggle: "notificationIgnoreAppTimeout", label: "Ignore the app's own timeout" },
                    { group: "History" },
                    { slider: "notificationHistoryMaxCount", label: "Keep at most", min: 10, max: 200, step: 10, when: "notificationHistoryEnabled" },
                ]
            }
        }
    },

    // ── Keyboard & Mouse ───────────────────────────────────────────────────────────────
    {
        id: "input", title: "Keyboard & Mouse", icon: "keyboard",
        blurb: "Layouts, key repeat, touchpad, mouse and shortcuts",
        rows: [
            { group: "Keyboard" },
            { custom: "KeyboardLayouts", keywords: ["language", "layout", "xkb", "switch layout", "variant"] },
            { slider: "keyboardRepeatDelay", label: "Repeat delay", min: 100, max: 2000, step: 50, unit: "ms",
              offValue: 0, offLabel: "Default", fallback: 600 },
            { slider: "keyboardRepeatRate", label: "Repeat rate", min: 1, max: 100, hint: "Characters per second",
              offValue: 0, offLabel: "Default", fallback: 25 },
            { group: "Touchpad" },
            { toggle: "touchpadTapToClick", label: "Tap to click" },
            { toggle: "touchpadNaturalScroll", label: "Natural scrolling", keywords: ["reverse scroll"] },
            { slider: "touchpadAccelSpeed", label: "Speed", min: -1, max: 1, step: 0.1, keywords: ["sensitivity", "pointer speed"] },
            { toggle: "touchpadDisableWhileTyping", label: "Ignore while typing", keywords: ["palm rejection"] },
            { group: "Mouse" },
            { slider: "mouseAccelSpeed", label: "Speed", min: -1, max: 1, step: 0.1, keywords: ["sensitivity", "pointer speed", "dpi"] },
            { toggle: "mouseNaturalScroll", label: "Natural scrolling", keywords: ["reverse scroll"] },
            { toggle: "mouseLeftHanded", label: "Left-handed", keywords: ["swap buttons"] },
            { choice: "focusFollowsMouse", label: "Focus follows the pointer",
              options: [[-1, "Default"], [1, "On"], [0, "Off"]], keywords: ["sloppy focus", "hover focus"] },
            { group: "Shortcuts" },
            { custom: "Shortcuts", keywords: ["keybinds", "hotkeys", "key bindings", "keyboard shortcuts"] },
            { action: "Shortcut cheat sheet", call: "showShortcutCheatsheet", icon: "help" },
            { page: "advanced", label: "Scrolling, clicking and more", icon: "tune" }
        ],
        pages: {
            advanced: {
                title: "Advanced",
                rows: [
                    { group: "Keyboard" },
                    { toggle: "keyboardNumlock", label: "Num Lock on at startup" },
                    { text: "keyboardOptions", label: "Keyboard options", placeholder: "grp:alt_shift_toggle,ctrl:nocaps",
                      hint: "XKB options, comma separated", keywords: ["xkb", "caps lock as ctrl", "compose key"] },
                    { text: "keyboardModel", label: "Keyboard model", placeholder: "pc105" },
                    { text: "keyboardKeymapFile", label: "Keymap file", placeholder: "~/.config/xkb/keymap.xkb" },
                    { group: "Touchpad" },
                    { slider: "touchpadScrollFactor", label: "Scroll speed", min: 0.1, max: 3, step: 0.1 },
                    { choice: "touchpadScrollMethod", label: "Scroll with",
                      options: [["default", "Default"], ["two-finger", "Two fingers"], ["edge", "The edge"], ["on-button-down", "A held button"], ["no-scroll", "Nothing"]] },
                    { choice: "touchpadClickMethod", label: "Right click with",
                      options: [["default", "Default"], ["clickfinger", "Two fingers"], ["button-areas", "The bottom-right corner"]] },
                    { toggle: "touchpadTapAndDrag", label: "Tap and drag" },
                    { toggle: "touchpadDragLock", label: "Drag lock", hint: "Lifting a finger briefly doesn't drop what you drag" },
                    { toggle: "touchpadMiddleEmulation", label: "Middle click with both buttons" },
                    { choice: "touchpadAccelProfile", label: "Acceleration",
                      options: [["default", "Default"], ["adaptive", "Adaptive"], ["flat", "Flat"]] },
                    { group: "Mouse" },
                    { slider: "mouseScrollFactor", label: "Scroll speed", min: 0.1, max: 3, step: 0.1 },
                    { choice: "mouseAccelProfile", label: "Acceleration",
                      options: [["default", "Default"], ["adaptive", "Adaptive"], ["flat", "Flat"]], keywords: ["mouse acceleration", "raw input"] },
                    { choice: "mouseScrollMethod", label: "Scroll with",
                      options: [["default", "The wheel"], ["on-button-down", "A held button"], ["no-scroll", "Nothing"]] },
                    { toggle: "hyprlandSwallowFocusClick", label: "First click only focuses a window" },
                    { group: "Tablet" },
                    { toggle: "hyprlandTabletEnabled", label: "Drawing tablet input", keywords: ["wacom", "pen"] }
                ]
            }
        }
    },

    // ── Beacon & Plugins ────────────────────────────────────────────────────────────
    {
        id: "beacon", title: "Beacon & Plugins", icon: "search",
        blurb: "What Beacon searches, and Archelon plugins",
        rows: [
            { group: "Beacon" },
            { toggle: "session:searchAppActions", label: "Search app actions", hint: "Like \"New private window\"" },
            { toggle: "dankLauncherV2IncludeFilesInAll", label: "Include files in results", hint: "In the ordinary search; Files › always shows them" },
            { toggle: "dankLauncherV2IncludeFoldersInAll", label: "Include folders in results" },
            { toggle: "launcherHistoryEnabled", label: "Remember what you open", hint: "Frequent apps come first" },
            { action: "Clear recently used apps", call: "clearLauncherHistory", confirm: true, icon: "delete", when: "launcherHistoryEnabled" },
            { group: "Plugins" },
            { custom: "PluginList", keywords: ["extensions", "add-ons", "archelon-plugin", "install plugin", "create plugin"] },
            { group: "Apps" },
            { custom: "LauncherHiddenApps", keywords: ["hide app", "rename app", "hidden apps"] }
        ]
    },

    // ── Power & Battery ────────────────────────────────────────────────────────────────
    {
        id: "power", title: "Power & Battery", icon: "battery_full",
        blurb: "Sleep, screen off, battery care and the power menu",
        rows: [
            { group: "Plugged in" },
            { choice: "acMonitorTimeout", label: "Turn off the screen after", options: IDLE_TIMES, keywords: ["screen off", "dpms", "idle"] },
            { choice: "acSuspendTimeout", label: "Sleep after", options: IDLE_TIMES, keywords: ["suspend", "idle"] },
            { choice: "acProfileName", label: "Power mode", options: POWER_PROFILES, keywords: ["performance", "power saver", "power profile"] },
            { group: "On battery" },
            { choice: "batteryMonitorTimeout", label: "Turn off the screen after", options: IDLE_TIMES, when: "cmd:hasBattery" },
            { choice: "batterySuspendTimeout", label: "Sleep after", options: IDLE_TIMES, when: "cmd:hasBattery" },
            { choice: "batteryProfileName", label: "Power mode", options: POWER_PROFILES, when: "cmd:hasBattery" },
            { toggle: "batteryAutoPowerSaver", label: "Power saver when the battery is low", when: "cmd:hasBattery" },
            { group: "Battery care" },
            { slider: "batteryChargeLimit", label: "Charge up to", min: 50, max: 100, unit: "%", when: "cmd:hasBattery",
              keywords: ["charge limit", "battery health", "80%"] },
            { action: "Apply the charge limit", call: "applyChargeLimit", icon: "battery_charging_full", when: "cmd:hasBattery",
              hint: "Asks for your password; not every laptop supports it" },
            { page: "advanced", label: "Battery alerts, power menu and more", icon: "tune" }
        ],
        pages: {
            advanced: {
                title: "Advanced",
                rows: [
                    { group: "Sleep" },
                    { choice: "acSuspendBehavior", label: "Plugged in: sleep means", options: SUSPEND_BEHAVIOURS, keywords: ["hibernate"] },
                    { choice: "batterySuspendBehavior", label: "On battery: sleep means", options: SUSPEND_BEHAVIOURS, when: "cmd:hasBattery" },
                    { toggle: "fadeToDpmsEnabled", label: "Fade before the screen turns off" },
                    { choice: "fadeToDpmsGracePeriod", label: "Fade for", options: GRACE_TIMES, when: "fadeToDpmsEnabled" },
                    { toggle: "lowerDisplayRefreshRateOnBattery", label: "Lower the refresh rate on battery", when: "cmd:hasBattery" },
                    { group: "Battery" },
                    { toggle: "batteryScaleToChargeLimit", label: "Show the charge limit as 100%", when: "cmd:hasBattery" },
                    { toggle: "batteryScaleAlertThresholds", label: "Scale alerts to the charge limit", when: "batteryScaleToChargeLimit" },
                    { toggle: "batteryNotifyChargeLimit", label: "Tell me when the limit is reached", when: "cmd:hasBattery" },
                    { slider: "batteryLowThreshold", label: "Low battery at", min: 5, max: 40, unit: "%", when: "cmd:hasBattery" },
                    { toggle: "batteryNotifyLow", label: "Low battery alert", when: "cmd:hasBattery" },
                    { slider: "batteryCriticalThreshold", label: "Critical battery at", min: 1, max: 30, unit: "%", when: "cmd:hasBattery" },
                    { toggle: "batteryNotifyCritical", label: "Critical battery alert", when: "cmd:hasBattery" },
                    { group: "Power menu" },
                    { custom: "PowerMenuActions", keywords: ["shutdown", "reboot", "hibernate", "boot entries", "firmware", "switch user"] },
                    { toggle: "powerMenuFirmwareSetup", label: "Offer restart into firmware setup", keywords: ["bios", "uefi"] },
                ]
            }
        }
    },

    // ── Lock & Login ───────────────────────────────────────────────────────────────────
    {
        id: "lock", title: "Lock & Login", icon: "lock",
        blurb: "When it locks, the lock screen, fingerprints and users",
        rows: [
            { group: "Locking" },
            { choice: "acLockTimeout", label: "Lock after (plugged in)", options: IDLE_TIMES, keywords: ["auto lock", "idle", "screen lock"] },
            { choice: "batteryLockTimeout", label: "Lock after (on battery)", options: IDLE_TIMES, when: "cmd:hasBattery" },
            { toggle: "lockBeforeSuspend", label: "Lock before sleep" },
            { toggle: "fadeToLockEnabled", label: "Fade before locking" },
            { group: "Lock screen" },
            { custom: "WallpaperPicker", target: "lock", keywords: ["lock screen wallpaper", "lock background"] },
            { custom: "LockWidgets", keywords: ["lock screen clock", "lock screen notifications", "lock screen weather", "media on lock screen"] },
            { group: "Fingerprint" },
            { custom: "Fingerprint", keywords: ["fprint", "fingerprint reader", "biometrics", "unlock with finger"] },
            { group: "Users" },
            { custom: "UserList", keywords: ["accounts", "add user", "admin", "profile picture", "avatar", "password"] },
            { page: "advanced", label: "Security keys and screen off", icon: "tune" }
        ],
        pages: {
            advanced: {
                title: "Advanced",
                rows: [
                    { group: "Locking" },
                    { toggle: "lockAtStartup", label: "Lock when the session starts" },
                    { choice: "fadeToLockGracePeriod", label: "Fade for", options: GRACE_TIMES, when: "fadeToLockEnabled" },
                    { toggle: "lockScreenPowerOffMonitorsOnLock", label: "Turn the screen off when locking" },
                    { choice: "acPostLockMonitorTimeout", label: "Screen off after locking (plugged in)", options: IDLE_TIMES },
                    { choice: "batteryPostLockMonitorTimeout", label: "Screen off after locking (on battery)", options: IDLE_TIMES, when: "cmd:hasBattery" },
                    { toggle: "loginctlLockIntegration", label: "Lock when the system asks", hint: "loginctl lock-session, lid close" },
                    { group: "Unlocking" },
                    { toggle: "enableFprint", label: "Fingerprint on the lock screen", hint: "Set up a finger above first" },
                    { toggle: "enableU2f", label: "Security key", keywords: ["yubikey", "u2f", "fido"] },
                    { choice: "u2fMode", label: "Security key is", options: [["or", "Instead of the password"], ["and", "Needed with the password"]],
                      when: "enableU2f" },
                    { toggle: "lockScreenSecurityKeyShortcutEnabled", label: "Shortcut to use the security key", when: "u2fMode=or" },
                    { text: "lockScreenSecurityKeyShortcut", label: "Shortcut", placeholder: "Ctrl+Q", when: "lockScreenSecurityKeyShortcutEnabled" },
                    { toggle: "lockPamExternallyManaged", label: "Use the system's login rules (PAM)", hint: "For setups that manage /etc/pam.d themselves" }
                ]
            }
        }
    },

    // ── Privacy & Security ─────────────────────────────────────────────────────────────
    {
        id: "security", title: "Privacy & Security", icon: "shield",
        blurb: "Security check, firewall, Secure Boot, clipboard history and screen time",
        rows: [
            { group: "Security check" },
            { custom: "SecurityCheck", keywords: ["security", "hardening", "encryption", "privacy", "wifi mac", "screen lock", "audit"] },
            { group: "Firewall" },
            { custom: "Firewall", keywords: ["ufw", "ports", "incoming", "network security"] },
            { group: "Secure Boot" },
            { custom: "SecureBoot", keywords: ["uefi", "sbctl", "signed boot", "tpm"] },
            { group: "AppArmor" },
            { custom: "AppArmor", keywords: ["mac", "confinement", "profiles", "sandbox"] },
            { group: "Docker" },
            { custom: "DockerSudo", keywords: ["docker group", "containers", "sudo"] },
            { group: "Clipboard" },
            { custom: "ClipboardSettings", keywords: ["clipboard history", "copy paste", "pinned clips"] },
            { group: "Screen time" },
            { toggle: "wellbeingEnabled", label: "Track screen time", keywords: ["wellbeing", "usage", "app limits"] },
            { custom: "Wellbeing", when: "wellbeingEnabled", keywords: ["daily limit", "app limits", "usage chart"] }
        ]
    },

    // ── Apps & Agents ──────────────────────────────────────────────────────────────────
    {
        id: "apps", title: "Apps & Agents", icon: "apps",
        blurb: "Default apps, what starts at login and how apps are named",
        rows: [
            { group: "Default apps" },
            { custom: "DefaultApps", keywords: ["browser", "mail", "file manager", "terminal", "pdf", "open with", "mime"] },
            { group: "Start at login" },
            { custom: "AutostartList", keywords: ["autostart", "startup apps", "login items"] },
            { page: "advanced", label: "App names and icons", icon: "tune" }
        ],
        pages: {
            advanced: {
                title: "Advanced",
                rows: [
                    { group: "Running apps" },
                    { info: "Match an app's window to the right name and icon when it reports an odd ID." },
                    { custom: "RunningApps", keywords: ["app id", "wm class", "icon substitution"] }
                ]
            }
        }
    },

    // ── System ─────────────────────────────────────────────────────────────────────────
    {
        id: "system", title: "System", icon: "settings",
        blurb: "Language, date and time, weather, updates and about",
        rows: [
            { group: "Language & region" },
            { custom: "Language", keywords: ["locale", "translation", "region", "date format language"] },
            { group: "Date & time" },
            { choice: "clockFormat", label: "Clock", options: [["auto", "System default"], ["12h", "12-hour"], ["24h", "24-hour"]],
              keywords: ["24 hour", "12 hour", "am pm"] },
            { toggle: "showSeconds", label: "Show seconds" },
            { choice: "clockDateFormat", label: "Date in the bar", options: DATE_FORMATS },
            { choice: "firstDayOfWeek", label: "Week starts on",
              options: [[-1, "System default"], [1, "Monday"], [0, "Sunday"], [6, "Saturday"], [2, "Tuesday"], [3, "Wednesday"], [4, "Thursday"], [5, "Friday"]] },
            { group: "Weather" },
            { toggle: "weatherEnabled", label: "Weather", keywords: ["forecast", "temperature"] },
            { toggle: "useAutoLocation", label: "Find my location automatically", when: "weatherEnabled" },
            { custom: "WeatherLocation", when: "!useAutoLocation", keywords: ["city", "location", "coordinates"] },
            { toggle: "useFahrenheit", label: "Fahrenheit", when: "weatherEnabled", keywords: ["imperial", "celsius", "units"] },
            { group: "Updates" },
            { custom: "UpdateStatus", keywords: ["archelon-update", "upgrade", "pacman", "release notes", "version"] },
            { toggle: "cmd:autoUpdate", label: "Update automatically", hint: "Takes new Archelon releases every hour; packages stay yours to upgrade" },
            { custom: "Rollback", keywords: ["snapshots", "snapper", "restore", "undo update", "archelon-rollback"] },
            { group: "Printers" },
            { custom: "Printers", keywords: ["cups", "print", "scanner", "printer queue"] },
            { group: "About" },
            { custom: "About", keywords: ["version", "hardware", "system info", "licence"] },
            { page: "advanced", label: "Clock details, update checks and more", icon: "tune" }
        ],
        pages: {
            advanced: {
                title: "Advanced",
                rows: [
                    { group: "Date & time" },
                    { toggle: "showAmPm", label: "Show AM/PM", when: "clockFormat!=24h" },
                    { toggle: "padHours12Hour", label: "Leading zero on hours", when: "clockFormat!=24h" },
                    { toggle: "showWeekNumber", label: "Show week numbers", keywords: ["calendar"] },
                    { choice: "lockDateFormat", label: "Date on the lock screen", options: DATE_FORMATS },
                    { choice: "calendarBackend", label: "Calendar", options: [["auto", "Automatic"], ["khal", "khal"], ["dankcal", "Built-in"]],
                      keywords: ["events", "caldav"] },
                    { group: "Weather" },
                    { choice: "windSpeedUnit", label: "Wind speed in", options: [["kmh", "km/h"], ["ms", "m/s"]], when: "weatherEnabled" },
                    { group: "Package update checks" },
                    { info: "How the bar checks for package updates (pacman, AUR, Flatpak). Archelon's own updates are above." },
                    { choice: "updaterIntervalSeconds", label: "Check", after: "applyUpdaterInterval",
                      options: [[900, "Every 15 minutes"], [1800, "Every 30 minutes"], [3600, "Every hour"], [14400, "Every 4 hours"],
                                [86400, "Once a day"], [0, "Never"]] },
                    { toggle: "updaterCheckOnStart", label: "Check at login" },
                    { toggle: "updaterPauseOnBattery", label: "Don't check on battery", when: "cmd:hasBattery" },
                    { toggle: "updaterNotify", label: "Tell me about new updates" },
                    { choice: "updaterNotifyMinSeconds", label: "At most", when: "updaterNotify",
                      options: [[0, "Every check"], [3600, "Hourly"], [14400, "Every 4 hours"], [86400, "Daily"], [604800, "Weekly"]] },
                ]
            }
        }
    }
];
