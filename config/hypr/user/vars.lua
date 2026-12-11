-- Shared values. Other modules read them with: local v = require("user.vars")
return {
  mod         = "SUPER",
  terminal    = "archelon-terminal",   -- Ghostty with a graphics card, foot otherwise (archelon-terminal)
  fileManager = "archelon-files",
  -- The default browser (Chrome; Chromium on ARM; whichever you make the default).
  browser     = 'gtk-launch "$(xdg-settings get default-web-browser)"',
}
