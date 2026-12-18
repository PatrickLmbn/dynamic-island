# Dynamic Island

A standalone floating "Dynamic Island" for KDE Plasma 6 on Wayland.

It is **not** a plasmoid and does not need a panel: it runs as its own
process, draws a layer-shell overlay at the top centre of your primary
display, and starts automatically at login.

![Collapsed island](docs/screenshot-collapsed.jpg)

![Expanded island with notifications](docs/screenshot-expanded.jpg)

![System tray audio panel](docs/screenshot-tray.jpg)

![Appearance settings](docs/screenshot-settings.jpg)

## Behaviour

- **Collapsed** — a top-attached liquid/waterdrop notch (264 × 34, including
  concave top ears) with a circular, spinning album cover on the left, the
  short date/time in the centre (`6:52 PM | Sun, Dec 13`) and an audio-reactive
  waveform on the right. Scroll on the pill to adjust volume, or middle-click
  to play/pause. The artwork is clipped by a Canvas circle, so it is always a
  perfect circle.
- **Hover** — gently swells and springs with a small bounce on contact, then
  smoothly blooms into the compact expanded island (468 × 148) when
  "open on hover" is enabled. Moving the pointer outside the open island
  collapses it automatically. With "open on hover" disabled, the bounce
  still plays as feedback but the island only opens on click.
- **Click outside** — a transparent full-screen catcher beneath the island
  also dismisses it immediately. `Esc` collapses it too.
- **Media** — reads any MPRIS2 player on the session bus (browser YouTube,
  Spotify, VLC, mpv, Elisa…): title, artist, album art (with ambient rim glow
  and click-to-focus window), smooth interpolated progress/seeking, multi-player
  switching, and transport controls.
  - The title marquee slides back and forth when it does not fit.
  - The album cover spins faster while playing, slower while paused.
  - Transport buttons and the volume row are centred next to the artwork.
- **Live Activities (toggleable in Settings → Activities)** — temporary
  Volume/Brightness HUD bar, **Timer / Pomodoro / Stopwatch** with chime,
  Battery/Charger/Bluetooth status pills, **PipeWire Mic / Camera / Screen
  Recording** privacy indicators (with app names & live `REC` timer), **KDE
  Connect** phone battery & Ring / Send Clipboard pill, and native **KIO Copy
  Progress** (`org.kde.kuiserver`) with live MB/s speed, Pause/Resume, and
  Cancel right on the copy pill.
- **Power-User Popovers** —
  - **Calendar** — click the date on the collapsed pill or the toolbar icon for
    a floating month calendar with live weather pill, local `.ics` events, and
    Date & Time settings.
  - **Clipboard History** — real-time Wayland clipboard history (`wl-paste` /
    `wl-copy`) with persistence, search, 1-click copy, and clear.
  - **File Shelf ("Notch Drop Zone")** — drag files onto the notch to park them
    while switching windows or virtual desktops, then drag them right back out.
- **Plasma-style System Tray (Settings → Tray)** — docks **below**, **left**,
  or **right** of the island with visible built-in controls (**Audio**,
  **Bluetooth**, **Wi‑Fi**, **Power**), live **StatusNotifier** app icons with
  full left/middle/right-click (`com.canonical.dbusmenu` native menus) and
  scroll support, a hidden-icons expander arrow, and a Plasma-style **Entries**
  configurator (`Auto` / `Shown` / `Hidden` / `Off` + `Always show all`).
- **Ergonomics & Multi-Monitor** — per-monitor fullscreen hiding (fullscreen
  videos on a secondary display won't hide the island on your main screen),
  **Display / Monitor Picker** in Settings (`Primary`, `Active`, or any
  monitor), and global keyboard shortcut **`Meta+I`** via `KGlobalAccel` (plus
  customizable Calendar / Clipboard / Shelf shortcuts in System Settings →
  Shortcuts → Dynamic Island).
- **Volume** — shown under the transport controls; controls the default
  PipeWire/PulseAudio sink with mute toggle.
- **Settings & session** — the gear button opens inline settings (`Gap & Look`,
  `Activities` and `Tray`), the timer button opens Quick Timer, and the
  system-tray bar below the island opens the drop-down tray settings; logout,
  restart and shutdown sit in the top-right header.
- **Placement** — follows the primary display chosen in System Settings
  (KScreen priority 1), resolved via `kscreen-doctor`.
- **Visible in captures** — the island is a normal layer-shell overlay, so it
  appears in screenshots and screen recordings like any other window.
- **No overlap** — the collapsed height is reserved at the top edge
  (`exclusionZone`), so maximized windows do not run underneath the island.
  The expanded panel still floats above them temporarily.

## Stack

- **UI:** QML (`qml/`), compiled into the binary as a Qt resource
- **Logic:** C++ Qt 6 / KF6 (`src/`)
  - `MprisController` — MPRIS2 discovery, multi-player switching, interpolation, seeking, window focus
  - `AudioMonitor` — 5-band PipeWire/PulseAudio spectrum via `parec`
  - `AudioController` — output/input devices and per-app streams via `pactl -f json`
  - `NetworkController` — Wi‑Fi state, nearby networks, rates and connecting via NetworkManager (`nmcli`)
  - `BluetoothController` — adapter power and paired devices via BlueZ (`bluetoothctl`)
  - `PowerController` — battery/health via UPower, profiles and sleep inhibitors via PowerDevil
  - `NotificationController` — Do Not Disturb notification inhibition
  - `StatusNotifierController` — StatusNotifier (tray icon) grid, including pixmap icons
  - `BrightnessMonitor` — sysfs backlight + PowerDevil D-Bus, with brightness control
  - `SystemMonitor` — UPower & BlueZ alerts + desktop notifications
  - `SessionController` — Plasma Logout/Restart/Shutdown prompts
  - `VolumeMonitor` — `wpctl`, falling back to `pactl`, plus the sink name
  - `IslandScreen` — primary screen via KScreen priority & Wayland input masking
  - `IslandConfig` — `~/.config/dynamicislandrc` + top panel sync
  - `WallpaperColor` — wallpaper colour via Plasma D-Bus

## Requirements

- KDE Plasma 6 on Wayland with KWin (developed against Plasma 6.8.4)
- Qt 6.5+ (developed against 6.11.2): Core, Gui, Qml, Quick, DBus
- KF6Config
- LayerShellQt
- A PipeWire or PulseAudio session for the volume controls
- NetworkManager (`nmcli`), BlueZ (`bluetoothctl`) and PowerDevil for the
  system tray page (each section degrades gracefully when missing)

Fedora:

```bash
sudo dnf install cmake gcc-c++ qt6-qtbase-devel qt6-qtdeclarative-devel \
  kf6-kconfig-devel layer-shell-qt-devel
```

## Quick install / uninstall

`install.sh` detects your package manager (`pacman` on CachyOS/Arch, `dnf` on
Fedora, `apt` on Kubuntu 24.10+/KDE Neon, `zypper` on openSUSE), installs the
required Plasma 6 / Qt 6 / PipeWire dependencies, builds, installs into
`~/.local`, enables the KWin capture-guard script, and launches the island:

```bash
./install.sh
```

To remove Dynamic Island (pass `--purge-config` to also remove `~/.config/dynamicislandrc`):

```bash
./uninstall.sh
```

## Build & install manually

```bash
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build -j4
cmake --install build
```

The install prefix defaults to `~/.local`, so nothing needs root.

Installs:

| Path | Contents |
|---|---|
| `~/.local/bin/dynamic-island` | executable |
| `~/.local/share/applications/dynamic-island.desktop` | app launcher |
| `~/.config/autostart/dynamic-island.desktop` | start at login |
| `~/.local/share/kwin/scripts/dynamic-island-capture-guard/` | KWin script |

## Screen-capture exclusion

KWin 6.8 has no client-side API for this, so the app asks KWin's scripting
engine to mark its window (`resourceClass == "dynamic-island"`) with
`excludeFromCapture = true` shortly after startup. A KWin script package is
also installed for good measure.

Enable it once (the installer does this automatically):

```bash
kwriteconfig6 --file kwinrc --group Plugins \
  --key dynamic-island-capture-guardEnabled true --notify
```

It loads with KWin at login. To activate it without logging out, load it
manually:

```bash
id=$(gdbus call --session --dest org.kde.KWin --object-path /Scripting \
  --method org.kde.kwin.Scripting.loadScript \
  "$HOME/.local/share/kwin/scripts/dynamic-island-capture-guard/contents/code/main.js" \
  dynamic-island-capture-guard | tr -dc '0-9')
gdbus call --session --dest org.kde.KWin --object-path /Scripting/Script$id \
  --method org.kde.kwin.Script.run
```

## Wi-Fi scanning permissions

NetworkManager only allows Wi-Fi scans without authentication from processes
attached to an active local login session. When the island is started through
`systemd-run --user` (as `install.sh` does) or another session helper,
NetworkManager returns only cached access points, so the Networks panel lists
just the connected network.

The island scans automatically on startup and whenever the Wi‑Fi panel opens.
To let those scans succeed without a password for members of the `wheel` group,
install the bundled polkit rule (the installer does this automatically):

```bash
sudo install -D -m 0644 packaging/polkit/50-dynamic-island-wifi-scan.rules \
  /etc/polkit-1/rules.d/50-dynamic-island-wifi-scan.rules
```

## Run

```bash
~/.local/bin/dynamic-island
```

Testing aids:

| Variable | Effect |
|---|---|
| `DYNAMIC_ISLAND_EXPANDED=1` | start with the island expanded |
| `DYNAMIC_ISLAND_NO_HOVER=1` | disable hover-to-open (click still opens) |
| `DYNAMIC_ISLAND_SCREENSHOT=/path/out.png` | grab the island surface and quit |
| `DYNAMIC_ISLAND_PAGE=0..3` | page to show for the screenshot (0 media, 1 timer, 2 settings, 3 tray) |
| `DYNAMIC_ISLAND_SETTINGS_TAB=0..1` | settings tab for the screenshot (Gap & Look, Activities) |
| `DYNAMIC_ISLAND_TRAY_SECTION=1..5` | open tray panel section (audio, Bluetooth, Wi‑Fi, power, status) |
| `DYNAMIC_ISLAND_TRAY_DIRECTION=0..2` | button dock side for the screenshot (0 below, 1 left, 2 right) |
| `DYNAMIC_ISLAND_SCREENSHOT_TARGET=tray` | grab the tray panel window instead of the island |

## Configuration

`~/.config/dynamicislandrc`:

```ini
[General]
# 0 = Plasma color scheme, 1 = wallpaper colour, 2 = custom
colorMode=0
customColor=#111115
customAccent=#ff6b45
# 35 – 100
opacity=96
# Keep maximized windows below the island
reserveSpace=true
# Reserved space at the top edge above maximized windows, 0 – 48 px
topGap=26
# Show the system tray bar below the island
trayEnabled=true
# Where the tray category buttons dock: 0 = below, 1 = left, 2 = right
trayDirection=0
```
