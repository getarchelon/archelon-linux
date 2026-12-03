-- Shared values. Other modules read them with: local v = require("user.vars")
return {
  mod         = "SUPER",
  terminal    = "foot",
  fileManager = "archelon-files",
  -- The default browser (Chrome; Chromium on ARM; whichever you make the default).
  browser     = 'gtk-launch "$(xdg-settings get default-web-browser)"',
}
