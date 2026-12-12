<p align="center"><img src="branding/logo/logo.svg" width="154" alt="Archelon logo: a pixel-art sea turtle swimming side on, its shell rimmed in red"></p>

<h1 align="center">Archelon</h1>
<p align="center"><b>Customisable and opinionated agentic Linux on Hyprland.</b></p>
<p align="center">
  <a href="https://github.com/getarchelon/archelon-linux/releases/latest"><img src="https://img.shields.io/github/v/release/getarchelon/archelon-linux?label=release&color=0ea5e9" alt="Latest release"></a>
  <a href="https://github.com/getarchelon/archelon-iso/releases/latest"><img src="https://img.shields.io/github/v/release/getarchelon/archelon-iso?label=USB%20image&color=0ea5e9" alt="Latest USB image"></a>
  <a href="https://archelon.sh"><img src="https://img.shields.io/badge/archelon.sh-website-0ea5e9" alt="Website"></a>
</p>

<p align="center"><img src="docs/screenshots/desktop.png" alt="The Archelon desktop: the workspaces, the time and the icons along the top, clock, weather, calendar and agent-limit widgets over an underwater wallpaper, and the Dock at the bottom" width="860"></p>

Archelon is Arch Linux built around AI agents. Your assistants come installed,
know where everything on the system is, and can change it for
you, with every root change behind a password prompt you approve. Around them: a quiet,
precise desktop (Hyprland and Archelon Shell) in near-black and ocean blue.

It runs on any x86_64 machine and installs on top of plain Arch in about three minutes;
everything after that is normal Arch: official packages, `pacman -Syu`. Supported
laptops are recognised and get their drivers automatically (see [Hardware](#hardware)).

Archelon is a fork of [Predarch](https://github.com/krnblds/predarch). It's named after
*Archelon*, one of the largest sea turtles that ever lived: an armoured shell around an Arch
core. The turtle logo and the wallpapers are original, drawn from code in `branding/`.

```sh
curl -fsSL https://raw.githubusercontent.com/getarchelon/archelon-linux/main/get.sh | sh
```

## The look

Near-black and ocean blue, the sea the turtle swims in: solid near-black panels edged with one
thin accent line, sharp 2 px corners on panels and windows alike, Inter type with JetBrains
Mono for the figures, a flat bar along the top edge, and quick motion with no shadows.
Everything follows one accent colour, so `archelon-theme crimson` turns every blue line red.

<p align="center"><img src="docs/screenshots/windows.png" alt="Three terminals tiled by Hyprland: fastfetch, btop and ls" width="860"></p>

Windows tile by default. **Super+Shift+K** makes every workspace float instead (Super+L
just the one in front): each window keeps its place and gets a slim titlebar in its own
colour, with close, maximise, tile and minimise as thin icons that light up under the
pointer. Drag one to an edge for half the screen, to a corner for a quarter, or to the
top to maximise; Snap Assist offers your other windows for the space left.

<p align="center"><img src="docs/screenshots/floating.png" alt="Files floating with its slim titlebar on the Classic desktop, the Dock below" width="860"></p>

**Super+Space** is one search for everything: apps, open windows, files, settings and
Archelon's own actions, with instant answers. Type `apps ` to browse everything installed,
grouped by what it's for.

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/search.png" alt="The search browsing installed apps grouped by use"></td>
    <td width="50%"><img src="docs/screenshots/answer.png" alt="The search answering 5 km in miles"></td>
  </tr>
  <tr>
    <td>Browse apps by use (<code>apps </code>)</td>
    <td>Answers right in the list</td>
  </tr>
</table>

<p align="center"><img src="docs/screenshots/widgets.png" alt="Close-up of the clock, weather, calendar and agent-limit widgets" width="360"><br>
Desktop widgets: clock, weather, calendar, agent limits; also battery, media, focus timer, notes and system info</p>

There is one look, Archelon's. Colours change with `archelon-theme` (or Settings ›
Appearance); anything beyond that is for themes and plugins.

## Agentic

**Claude Code**, **Codex**, **Grok** and **Antigravity** come installed, each signed in
with your own account. Open a terminal (Super+Return) and run one: `claude`, `codex`,
`grok`, `agy`. They work on Archelon like on any Linux, with one difference: they are
given Archelon's guide (`/usr/share/archelon/AGENTS.md`), so they know where everything
lives and how to change it ("make the gaps smaller", "install VS Code and theme it to
match"). Anything that needs root asks for your password first, in a dialog. The bar and
a desktop widget show how much of each plan's limit you've used.

Beacon › Plugins › Create hands a description to one of them in a terminal: it asks what
to call the plugin, builds it, tests it, and asks before publishing.

### CommandSlate

[CommandSlate](https://commandslate.ai), the agentic desktop workspace (threads, agents,
terminals and git in one window), comes installed on x86_64, set up for Archelon: the four
agents above ready in it, its colours following `archelon-theme` (an **Archelon** theme
that changes with the accent and light/dark mode), and `~/Developer` as its workspace
folder. It updates itself. `archelon-commandslate` manages it:

| | |
| --- | --- |
| `archelon-commandslate install` | Download the current Linux build from commandslate.ai's feed, check its SHA-512, install it in your home with a launcher entry (`--if-online`: offline, do nothing) |
| `archelon-commandslate configure` | The Archelon setup again (settings you've changed in CommandSlate are kept) |
| `archelon-commandslate status` | What's installed, where, and which agents it finds |

Installed offline from the USB stick, it downloads at the first login that's online.
`--no-ai` leaves it out.

### Neovim

`nvim` starts with Archelon's own small config when you have none: lazy.nvim, treesitter,
telescope (with fd and ripgrep), which-key, gitsigns, lualine, and language servers
through Mason for TypeScript/JavaScript, Python, Go, Rust and C# (each once its language
is installed, from the developer menu or yourself). Its colours follow `archelon-theme`
live. Space is the leader; press it and wait for the list, and `:help archelon` has every
key. Offline (a USB install) it opens straight away with its keys and a built-in colour
scheme; the plugins download in the background the first time it starts online. The
config lands in `~/.config/nvim` once and is yours from then on: Archelon never changes
it, and a config of your own is never touched. The original is `nvim/` in this repo.

## What you get

| In the launcher | |
| --- | --- |
| **Files** | Archelon's own file browser: tabs, split view, thumbnails, drives |
| **Google Chrome** | Browser (the default; Firefox if Chrome can't be installed) |
| **Geary** | Email |
| **Ghostty** / **foot** | The terminal (Super+Return), with zsh: suggestions as you type, syntax colours, a starship prompt. Ghostty with a graphics card, foot in a virtual machine (it needs no OpenGL); pick one for good in Settings › Apps › Default apps |
| **Screenshot: Capture Area**, **Screenshot: Fullscreen** | To the clipboard and Pictures/Screenshots (also Print / Shift+Print, or Alt+Shift+4 / Alt+Shift+3 as on a Mac) |
| **Screen Recording: Record Area**, **Record Fullscreen**, **Stop** | Video to Videos/Recordings, file copied to the clipboard (also Ctrl+Print / Ctrl+Shift+Print; press again to stop) |
| **Screenshot or record** | Alt+Shift+5, as on a Mac: a toolbar to capture or record the screen, a window, or a selection you can move and resize (press again to stop recording) |
| **Theme** | Recolour everything |
| **Update** | Update Archelon and every package, in a terminal (`archelon-update`) |

Also: GitHub CLI, git set up with your name and email, PipeWire audio, Bluetooth,
NetworkManager, power profiles, zram swap. Steam, gamemode and MangoHud with `--gaming`.
Archelon Shell already covers Wi-Fi, Bluetooth, audio and notifications, so there are no
extra applets.

## Developer menu

Type `dev ` in Beacon (or search "Developer") for **Developer › Install**: each app with
Install or Installed, Enter to install it, and **Install all recommended**. Installs run in
a terminal so you see them, and ask for your password once.

| | |
| --- | --- |
| Editors | Visual Studio Code (themed to match), Zed, JetBrains Toolbox |
| Runtimes | Node.js LTS through mise (npm, corepack), Python + uv, Go, Rust (rustup, stable), .NET SDK 11 |
| Containers | Docker with Compose and Buildx (asks for your password; `archelon-docker-sudoless` to stop that) |
| Dev apps | CommandSlate, Bruno, DBeaver, GitLab CLI (glab), GitHub CLI (gh) |

```sh
archelon-dev list                   # each app and whether it's installed (--json for scripts)
archelon-dev install zed go         # these
archelon-dev install --recommended  # all of them
archelon-dev remove docker
```

The list is [packages/dev-menu.toml](packages/dev-menu.toml). VS Code, JetBrains Toolbox,
.NET SDK 11 (Arch's own is still 10) and Bruno are built from the AUR with makepkg (no AUR
helper), downloading only from their vendors' hosts. `install.sh --with=dev` installs the menu's Arch packages up front.

## Plugins

Beacon (Super + Space) finds what plugins add, and **Plugins ›** lists them: each one's
actions, shortcuts and permissions, with Turn off, Update and Remove. **Browse** installs
from the reviewed list; **Create a plugin** takes a sentence ("copy my public IP") and has
your agent build it, test it and, if you say yes, publish it to GitHub.

A plugin is a folder: `plugin.toml` says what it adds (Beacon entries, shortcuts,
hooks for login, updates, theme and look changes, settings) and an optional `main.lua`
holds the logic. The Lua runs in a sandbox: it reaches the desktop only through
`archelon.*` calls, each behind a permission you agree to when you install (notify, open,
clipboard, timer, a named program, a named website).

```sh
archelon-plugin list                      # what's there, and why anything is off
archelon-plugin install owner/repo        # anyone's plugin, from GitHub or any git URL
archelon-plugin new my-thing              # yours, in ~/.config/archelon/plugins/my-thing
archelon-plugin publish my-thing          # to GitHub as archelon-plugin-my-thing
```

Built in: Themes and looks, Screenshots and recording, Power, Quick links, and a Focus
timer (Super + Alt + F). To change one, copy it from `/usr/share/archelon/plugins` to
`~/.config/archelon/plugins`: yours wins. The whole format is in
[plugins-guide.md](system/usr/share/archelon/plugins-guide.md), written so an AI agent
gets it right first time.

## Themes

One choice recolours the whole desktop: bar and launcher, window borders, GTK and Qt
apps, the terminal and code editors. Open **Theme** from the launcher, pick a
wallpaper (Super+Y; each one is a theme), or:

```sh
archelon-theme              # menu
archelon-theme forest       # ocean (the default), crimson, ember, amber, forest, ocean, indigo, violet, rose, mono
archelon-theme '#3b82f6'    # any colour
archelon-theme wallpaper    # colours from your wallpaper
archelon-theme light        # or dark, toggle
```

<p align="center"><img src="docs/screenshots/themes.png" alt="The same desktop in four themes, each with its own wallpaper: ocean, crimson, violet and white" width="860"></p>

16 wallpapers come with it, all Archelon's own: the signature turtle over a field of shell
plates, and a prehistoric sea in every theme colour, the giant turtle swimming in three of
them. Each one leads with a colour, so picking a theme picks a wallpaper to match.

<p align="center"><img src="branding/wallpapers/archelon-signature.png" alt="The signature wallpaper: the pixel turtle swimming side on over a faint field of shell plates, a thin red line below it" width="860"></p>

## A quiet boot

No boot menu (hold Space, or Esc with GRUB, to see it), no scrolling text: the Archelon
splash, then the login screen. Works with systemd-boot and GRUB.

## Hardware

Archelon isn't tied to any machine and has no per-model tuning: every PC or laptop gets
the same desktop, with Arch's official and community drivers for the GPUs it finds
(Mesa for Intel and AMD; NVIDIA's open driver for RTX 20 / GTX 16 and newer, nouveau for
older cards) and the CPU's microcode. Driver settings are the packages' own.

**Two GPUs.** On a laptop with an integrated and an NVIDIA GPU, Hyprland picks the GPUs.
Start a program on the NVIDIA one with `DRI_PRIME=1 <command>` on nouveau (in Steam:
`DRI_PRIME=1 %command%`) or `prime-run <command>` on NVIDIA's driver.

## Install

**From a USB stick (no internet needed):** get
[Archelon USB Maker](https://github.com/getarchelon/archelon-iso/blob/main/usb-maker/README.md)
for Windows, macOS or Linux, or download the image from the
[USB image releases](https://github.com/getarchelon/archelon-iso/releases/latest). Every
Archelon release gets one, with every package on it. Start the computer from the stick
(UEFI), answer a few questions, and it installs at the speed of the disk: the disk
encrypted, on btrfs with snapshots you can roll back to. Details in the
[image's README](https://github.com/getarchelon/archelon-iso#install).

**On top of an existing Arch install:**

1. Install Arch Linux ([guide](https://wiki.archlinux.org/title/Installation_guide), or
   `archinstall`) with a user that can use `sudo`.
2. Boot into it, connect to the internet, and run the command at the top of this page.
   Or by hand:

```sh
git clone https://github.com/getarchelon/archelon-linux.git && cd archelon-linux
./install.sh --dry-run   # every step it would take; changes nothing
./install.sh
```

It asks for your password and your git name and email, then runs unattended and shows one
line per stage. Everything the commands print goes to a log in `~/.cache/archelon/`.

Options: `--gaming`, `--no-ai`, `--yes`, `--dry-run`.

To update later, run `archelon-update` (see [Updating](#updating)). Running the installer
again also works and resets Archelon's files to the current version. Files it replaces in
`~/.config` are backed up to `~/.config/archelon-backup/<date>/`, and system files to
`<file>.pre-archelon`.

**Moving to another disk:** running from a USB SSD and want Archelon on the internal drive?

- `sudo tools/install-to-disk.sh /dev/nvme0n1` does a clean install there and carries your
  data over: keys, git and app logins, AI tool logins, projects, documents, Wi-Fi networks,
  same user and password. Archelon installs itself on first login.
- `sudo tools/clone-to-disk.sh /dev/nvme0n1` copies the running system as it is instead.

Both erase the target disk and leave the running system untouched.

## Updating

```sh
archelon-update             # the newest signed release, the system (pacman -Syu), new migrations
archelon-update --dry-run   # what it would do; changes nothing
```

Hyprland moves only to a version Archelon has tested: a newer one waits, with its own
libraries, while everything else updates, and comes in with the next release that lists
it (`packages/hyprland-tested.txt`). After an upgrade, `archelon-update` checks that
Hyprland still starts and your config still loads, and builds the titlebars for it
ahead of your next login.

Or open **Update** from the launcher (Super+Space): it runs the same command in a
terminal, which stays open until you press a key. **Settings → Software updates** shows
the version and commit this computer runs, whether Archelon has moved on, and the same
Update button.

To stay in step without thinking about it, `archelon-update --auto on` (or *Update
automatically* in Settings) runs it every hour: it takes a new release, applies its
fixes, rebuilds the shell when that changed, and sends a notification when something
changed. Packages (`pacman -Syu`) stay your call.

**Only signed releases.** An install moves from one release (`vX.Y.Z`) to the next, and
only once the release's signature checks out against `keys/release-signers` from the
version it already runs: a key it already trusts. A push to the repo, or a release signed
with any other key, changes nothing; `archelon-update` says so and stays where it is. A
new release key only counts once a release signed by the old one has brought it.
Installs from before 0.5 trust the first key once, when they take that release. Working
on Archelon itself? `archelon-update --follow main` pulls the main branch instead
(unsigned), as a checkout run through `tools/distro-dev` does.

**Rolling back.** Installs from the USB image (btrfs with snapper) take a snapshot before
every package change and before Archelon's system fixes. `archelon-rollback` lists them;
`archelon-rollback <number>` makes the system as it was then (after a restart), leaving
your home folder alone; `archelon-rollback --undo` reverses that.

Fixes reach existing installs as **migrations**: small scripts in `migrations/`, named
`<unix time>-<what>.sh`, that change only what's needed (one line of a config, say) and
keep your own edits. Each runs once, oldest first; done ones are recorded in
`~/.local/state/archelon/migrations/` (per user) and, for system-wide ones, in
`/var/lib/archelon/migrations/`. A new install marks every existing migration done, so
it starts from today. If one fails, the update stops there and it runs again next time.
Root steps ask for your password (sudo in a terminal, a password dialog otherwise);
`--no-upgrade` and `--no-pull` skip those steps.

Installed before `archelon-update` existed? Run it once from the repo, and it installs
itself: `git -C ~/.local/share/archelon pull && ~/.local/share/archelon/system/usr/local/bin/archelon-update`.

**Writing a migration:** bring an old install to what `install.sh` sets up now, no
further. It is sourced with `set -Eeuo pipefail` and the installer's helpers (`run`,
`as_root`, `info`, `warn`); exit 0 when done or when there's nothing to do. It must be
safe to run twice, and on a machine that never needed it. Put `# scope: system` on a line
of its own for one that only changes files outside home. `tests/migrations.sh` runs them.

## Security

- **Firewall:** ufw, on from the start: nothing comes in, everything goes out. Open a port
  with `sudo ufw allow <port>/tcp`. Docker publishes container ports around ufw, so bind
  them to `127.0.0.1` unless you mean to share them.
- **Disk encryption:** the USB installer encrypts the disk (LUKS2) unless you say no; the
  password is asked at power-on, on the boot splash. Installing on top of Arch keeps
  whatever disk setup you chose.
- **Root:** always behind your password (sudo in a terminal, a dialog otherwise). Nothing
  runs as root without it.
- **AI agents:** they run in your terminal as you, and ask before they run commands, as
  they normally do; root is behind your password like everything else.
- **Updates:** signed releases only (see [Updating](#updating)); package security fixes
  come from Arch through `pacman -Syu`.
- **Rollback:** snapshots before changes, on USB installs (see [Updating](#updating)).
- **Hardening:** kernel settings that cost a desktop nothing (kernel addresses hidden, no
  kexec, unprivileged BPF off, no ICMP redirects; `/etc/sysctl.d/30-archelon-hardening.conf`),
  network protocols and filesystems a desktop never uses blocked from loading, and
  AppArmor on, with the profiles Arch ships.
- **Wi-Fi privacy:** each network sees its own made-up hardware address (the same each
  time you join it), scans use random ones, and IPv6 goes out from temporary addresses.
- **Screen lock:** after 10 minutes away (5 on battery) and before sleep; Settings › Power
  changes it.
- **Security Check:** `archelon-security` (Security Check in the launcher, and at the top
  of Settings › Privacy & Security) lists what
  protects this computer (disk encryption, Secure Boot, firewall, AppArmor, Wi-Fi
  privacy, the SSH server, the screen lock, updates) and the command that fixes the rest.
- **Secure Boot with your own keys:** `archelon-secureboot` walks you through it: it
  signs the boot loader and unified kernel images (kernel, initramfs and command line
  together, so the part that asks for the disk password can't be swapped), and puts your
  keys in the firmware next to Microsoft's. `archelon-secureboot undo` goes back.
- **Docker without root by default:** you're not put in the `docker` group (it's root
  without a password); `docker` asks for your password through sudo.
  `archelon-docker-sudoless on` joins the group, after a warning.
- **Fingerprint:** `archelon-fingerprint` (Fingerprint, in the launcher) sets up unlocking
  sudo, password dialogs and the lock screen with your finger, in one guided screen. Your
  password always works too; the login screen keeps asking for it, since it also unlocks
  the keyring with your apps' logins. Sensors that don't yet tell fingers apart reliably
  on Linux aren't offered (`/usr/share/archelon/fingerprint-unreliable`).
- **Firmware:** fwupd keeps its list fresh; `archelon-update` says when firmware updates
  (BIOS, Secure Boot lists) are waiting; `fwupdmgr update` applies them.

Found a problem? [SECURITY.md](SECURITY.md) says how to report it privately.

## Your accounts stay yours

Archelon contains no credentials or personal data. Sign in to the AI tools and GitHub
with your own accounts after installing.

## Repository

```
install.sh, get.sh    the installer and the one-command bootstrap
lib/  steps/          shared helpers, one file per install stage
migrations/           fixes for existing installs, run by archelon-update
plugins/              the built-in plugins and the curated list (catalog.toml)
packages/             package lists (base, desktop, apps, per GPU vendor, gaming)
system/               files installed under / (session, greeter, helpers, the agent guide)
config/               ~/.config files: hypr, foot, starship, fastfetch
branding/             logo, wallpapers, boot splash, os-release
shell/                Archelon Shell: its source (src/, forked from DMS) and build
docs/screenshots/     the pictures in this README
tools/                install-to-disk.sh, clone-to-disk.sh, test-vm.sh
```

## Contributing

```sh
sudo pacman -S gitleaks shellcheck qemu-desktop edk2-ovmf
git config core.hooksPath .githooks   # blocks commits that contain secrets
tools/test-vm.sh install              # fresh Arch VM, runs the installer in it
tools/test-vm.sh gui                  # look at the result (login: archelon / archelon)
```

**Releasing:** installs follow `main`; a release names a point on it. Bump `VERSION`
(0.1.0 → 0.1.1 for fixes, 0.2.0 for new features), commit, then tag it with the release
notes as the message and push both:

```sh
git tag -a v0.1.1 -m "Archelon 0.1.1" -m "What changed, in a few lines."
git push origin main v0.1.1
```

The Release workflow checks the tag matches `VERSION`, runs the tests and publishes the
GitHub release from the tag message. `archelon-update` shows the version and commit
(`v0.1.1 (1a2b3c4)`) and updates `/etc/os-release` when the version changes.

CI runs shellcheck, gitleaks over the whole history, and an installer dry run in an Arch
container on every push.

## Licence

MIT (see `LICENSE`). Archelon builds on Arch Linux, Hyprland, Quickshell and
DankMaterialShell (Archelon Shell began as a fork of its UI), which are separate projects, and isn't affiliated with any laptop maker. Product names are
used only to say which hardware has been tested.
