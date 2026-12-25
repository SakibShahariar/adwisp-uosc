# Adwisp uosc

**Adwisp is a libadwaita-inspired visual redesign of [uosc](https://github.com/tomasklaen/uosc) for mpv.** Its goal is to bring the visual language of modern GTK4/libadwaita applications to the mpv on-screen interface: calm surfaces, consistent rounded geometry, clear hierarchy, restrained hover states, and coherent controls.

Adwisp renders through mpv's ASS overlay system; it does **not** embed native GTK widgets. Instead, it recreates libadwaita's design language in a lightweight, configurable player interface. Semantic color roles allow users to supply their own palette, including Matugen-generated colors.

Because the interface is drawn by mpv rather than GTK, toolbar and headerbar controls use pointer-driven hover/pressed feedback rather than native GTK focus rings or widget accessibility semantics. Menus retain their own keyboard navigation and selection behavior.

### Accessibility and input limitations

Adwisp is an mpv ASS OSD, not a native GTK/libadwaita widget tree. This distinction has practical limits:

- **Screen readers:** OSD controls do not expose native GTK accessibility roles, names, values, or a navigable accessibility tree. Screen-reader users should not expect the toolbar or menus to be announced like a native application.
- **Keyboard:** uosc menus support keyboard navigation and selection. Toolbar and headerbar actions are primarily pointer-driven and do not currently provide a complete tab/focus-navigation model.
- **Focus visibility:** pointer hover and pressed feedback are visual states, not substitutes for a persistent keyboard focus indicator.
- **Touch and gestures:** interaction follows mpv's mouse/input event model. Dedicated touch gestures, multi-touch, and mobile-style hit-target guarantees are not provided.
- **Scaling:** dimensions are calculated by the OSD layout and mpv display scale. This is not the same as GTK text scaling or per-widget accessibility scaling.
- **Contrast:** semantic palette roles are configurable, but custom palettes can still produce insufficient contrast. Users should verify their chosen colors against the actual video and OSD backgrounds.

These are architectural limitations of an ASS-rendered overlay, not evidence that Adwisp has native GTK accessibility support. Improvements to keyboard operation and visual state consistency are possible, but native screen-reader integration would require a different UI architecture or support from mpv itself.

Alongside the visual redesign, Adwisp provides a truly centered primary transport group and a right-aligned toolbar with distinct volume, playback-mode, track, and player-action groups, a persistent headerbar, playback history, a local media library, and additional playback/settings panels. The track title lives in the header, and the full-width timeline sits beneath the control row with elapsed and remaining times at opposite ends.

The fork is currently based on **uosc 5.11.0**. The current Adwisp updater version identifier is **0.1.0**.

## Features

- A configurable libadwaita-inspired visual system with semantic surface, accent, hover, selected, and destructive roles.
- Consistent headerbar, menu, transport, volume, timeline, and secondary-overlay styling.
- The bottom toolbar uses three zones: volume and loop controls on the left, centered transport, and track/player actions on the right.
- Persistent top bar and progress line.
- uosc menus for file, playback, audio, subtitle, and video actions.
- Recent playback history with resume positions.
- Local media library for audio and video with directory navigation, configurable roots, and favorites.
- Adwisp preferences for history enablement and history size.
- Still-image fit and zoom controls.
- Playback settings for speed, A–B loop, repeat, hardware decoding, and deinterlacing.
- Video controls for aspect ratio, zoom, scaling, brightness, contrast, and saturation.

Pause and buffering overlays intentionally keep their video-dimming layer neutral; only the pause glyph and buffering spinner use the configurable accent color. This preserves readability over changing video frames while keeping status indicators visually connected to the rest of the interface.

The project does not currently provide a wallpaper integration or a custom add-to-playlist dialog; those placeholder menu items have been removed rather than presented as working features.

## Requirements

- mpv with Lua scripting enabled.
- A supported desktop platform for the included `ziggy` helper.
- `curl` and `bash` are required by the Linux self-updater when a compatible Adwisp release is published.

## Installation

The repository is a source tree, not a ready-to-run mpv configuration directory. Install the entry point as a `uosc` directory under mpv's script directory (`uosc/main.lua`), with its companion directories inside that same `uosc/` directory, because the script loads modules (such as `lib/std`) and its helper relative to its own directory. Installing it as a single `uosc.lua` file directly in the scripts directory does not work: mpv only adds a directory script's folder to the Lua `package.path`, so the relative `require` calls would fail.

### Linux

Run these commands from the repository root:

```sh
MPV_SCRIPTS="${XDG_CONFIG_HOME:-$HOME/.config}/mpv/scripts"
mkdir -p "$MPV_SCRIPTS/uosc"
cp main.lua "$MPV_SCRIPTS/uosc/main.lua"
cp adwisp_features.lua adwisp_panels.lua "$MPV_SCRIPTS/"
cp -r elements lib bin intl char-conv "$MPV_SCRIPTS/uosc/"
```

### macOS

Use the same commands, but set the script directory to:

```sh
MPV_SCRIPTS="$HOME/Library/Application Support/mpv/scripts"
```

### Windows (PowerShell)

Run from the repository root:

```powershell
$mpvScripts = Join-Path $env:APPDATA "mpv\scripts"
$uoscDir = Join-Path $mpvScripts "uosc"
New-Item -ItemType Directory -Force -Path $uoscDir | Out-Null
Copy-Item .\main.lua (Join-Path $uoscDir "main.lua") -Force
Copy-Item .\adwisp_features.lua, .\adwisp_panels.lua $mpvScripts -Force
Copy-Item .\elements, .\lib, .\bin, .\intl, .\char-conv $uoscDir -Recurse -Force
```

Restart mpv after installation. The Adwisp feature and panel scripts are loaded automatically from the same mpv scripts directory.

## Key bindings

The toolbar hamburger opens the Adwisp main navigation menu; the gear button opens Adwisp Settings directly. These are the two dedicated entry points, so settings are not duplicated in the main menu.

The panel scripts register these defaults:

| Binding | Action |
|---|---|
| `Ctrl+Alt+M` | Open Adwisp main menu |
| `Ctrl+Alt+F2` | Open media library |
| `Ctrl+Alt+F3` | Open recent history |
| `Ctrl+Alt+F4` | Open settings panel |
| `Ctrl+Alt+F5` | Open Adwisp preferences |
| `Ctrl+Alt+F6` | Open playback settings |
| `Ctrl+Alt+F7` | Open video settings |

These can conflict with existing mpv bindings; change or remove them in the corresponding script if needed.

## Configuration

uosc reads its script options from mpv's `script-opts/uosc.conf`. Create the directory and file under your mpv configuration directory if you want to override defaults:

- Linux: `~/.config/mpv/script-opts/uosc.conf`
- macOS: `~/Library/Application Support/mpv/script-opts/uosc.conf`
- Windows: `%APPDATA%\mpv\script-opts\uosc.conf`

The fork's default controls and dimensions are defined in `main.lua`. The playback overlay auto-hides by default while media is playing: the in-overlay title bar, timeline, volume, and controls fade away after the mouse cursor is hidden, and reappear when you move the mouse. The overlay stays visible while paused or while a menu is open. The timeout follows mpv's `cursor-autohide` setting (mpv's default is 1000 ms); the native window title bar is not affected. Set `autohide=no` to disable this behavior, or change `timeline_persistency`, `controls_persistency`, `volume_persistency`, and `top_bar_persistency` if you want elements to remain visible in other states. Videos open in **Fit (no crop)** mode by default: the complete frame is scaled to fit inside the mpv window while preserving its aspect ratio. If the aspect ratios differ, empty bars are expected; the video is not enlarged or cropped to fill the window. Adwisp also enforces `keepaspect=yes` and `panscan=0` when a file loads to prevent aspect distortion and overscan cropping. In Video Settings, **Video size** cycles between Fit (no crop), Original size, and Downscale large only; **Scaler filter** independently controls the resampling algorithm. Set `video_unscaled=yes` in `script-opts/uosc.conf` if you prefer Original size as the default. Colors are configurable through uosc's `color` option. Without an external palette, Adwisp uses an Adwaita-dark-inspired baseline for its foreground, background, and semantic roles; explicit `color=` values and Matugen-generated roles take precedence. Existing uosc colors remain valid, and Adwisp exposes semantic roles for a coherent libadwaita-inspired appearance:

- `surface`, `surface_variant` — elevated menu and control surfaces.
- `hover`, `selected`, `accent`, `accent_text` — interaction and primary-action states.
- `destructive`, `destructive_text` — destructive actions such as closing mpv.
- `muted`, `separator` — secondary content and dividers.

Set them in the same comma-separated `color=` option, for example `color=surface=202020,surface_variant=303030,hover=454545,selected=3a5068,accent=62a0ea,accent_text=ffffff`. These are examples only; use values from your own Matugen-generated palette. Interaction strengths can be adjusted with `opacity=hover=0.20,pressed=0.30,selected=0.16,active=0.22,separator=0.12`. Hover and pressed feedback are intentionally distinct from persistent selected/active states.

External tools that regenerate `uosc.conf` (such as a Matugen post-hook) can apply the new options to a running mpv without restarting it by sending the `reload-options` script message to uosc over mpv's IPC socket (see `input-ipc-server` in the mpv manual), which re-reads `script-opts/uosc.conf` and re-renders the UI.

### Matugen integration (Linux)

Adwisp ships a dark Material You template at `contrib/matugen/adwisp-uosc.conf`. It maps Matugen's dark surface, on-surface, primary, error, tertiary, and outline roles to **both** uosc's original foreground/background/curtain/status color keys and Adwisp's semantic roles. This matters because older uosc elements (including text, timeline, volume, and overlays) still consume the original keys; exporting only the newer semantic roles leaves those parts on the built-in fallback palette. The reload helper updates only the generated `color=` and `opacity=` options in `uosc.conf`, preserving unrelated player settings.

Install the template and helper:

```sh
mkdir -p ~/.config/matugen/templates ~/.local/bin ~/.config/mpv/script-opts
cp contrib/matugen/adwisp-uosc.conf ~/.config/matugen/templates/adwisp-uosc.conf
cp contrib/matugen/reload-uosc.sh ~/.local/bin/adwisp-uosc-reload
chmod +x ~/.local/bin/adwisp-uosc-reload
```

Add an IPC socket to mpv's `mpv.conf`:

```ini
input-ipc-server=~~/mpv.sock
```

Register the template in `~/.config/matugen/config.toml`:

```toml
[templates.adwisp-uosc]
input_path = '~/.config/matugen/templates/adwisp-uosc.conf'
output_path = '~/.config/mpv/script-opts/adwisp-colors.generated.conf'
post_hook = '"$HOME/.local/bin/adwisp-uosc-reload"'
```

Install `socat` for live reload (`sudo dnf install socat` on Fedora). Matugen will then regenerate the palette, merge it into `uosc.conf`, and send `reload-options` to a running mpv instance. If mpv is not running or its socket is unavailable, the generated colors are still saved and will apply the next time mpv starts. The helper defaults to `$XDG_CONFIG_HOME/mpv/mpv.sock` (or `~/.config/mpv/mpv.sock`); set `MPV_IPC_SOCKET` in the Matugen `post_hook` if your socket uses another path.

Adwisp feature data is stored in mpv's configuration directory by default:

- `adwisp-recent.json` — recent files and resume positions.
- `adwisp-library.json` — library roots and favorites.
- `adwisp-preferences.json` — history preferences.

The library menu can add the directory of the currently playing local file as a root, or add any existing local folder by typing or pasting its path. It can add the current file to favorites and add or remove the folder currently being browsed. Saved roots and favorites that are no longer available are shown as unavailable rather than opened.

## Updating

The updater checks **this repository**, not upstream uosc. It will not run the upstream uosc installer over Adwisp. Automatic updates require a published Adwisp GitHub release containing the platform installer asset:

- Linux/macOS: `adwisp-install-unix.sh`
- Windows: `adwisp-install-windows.ps1`

Until a compatible Adwisp release exists, the updater reports that no release is available. To update manually, download the latest source and repeat the installation steps above. Upstream uosc releases are not interchangeable with Adwisp releases.

## Troubleshooting

- **The uosc overlay does not appear:** confirm that `main.lua` is installed at `scripts/uosc/main.lua`, and that `elements/`, `lib/`, `bin/`, `intl/`, and `char-conv/` are inside that same `uosc/` directory. Do not install it as a flat `scripts/uosc.lua` file.
- **Adwisp menus are missing:** confirm that both `adwisp_features.lua` and `adwisp_panels.lua` are in mpv's `scripts/` directory and check mpv's log for Lua script errors.
- **The updater reports no release:** no automatic update can be installed until this repository publishes a release with the required platform installer asset. Use the manual installation steps instead.
- **A shortcut does nothing:** check for conflicting mpv key bindings. Settings uses `Ctrl+Alt+F4`; Adwisp preferences uses `Ctrl+Alt+F5`.
- **The helper binary cannot run:** verify that the matching executable under `bin/` is present and executable. Set `MPV_UOSC_ZIGGY` if you keep it elsewhere.

For diagnostic output, start mpv with `--msg-level=all=debug` and look for messages from `uosc` and `Adwisp`.

## Development

Lua source targets mpv's Lua 5.1 runtime. Run the syntax checks and source-contract tests locally:

```sh
lua5.1 -v
find . -type f -name '*.lua' -not -path './.git/*' -print0 | xargs -0 -r -n1 luac5.1 -p
python3 -m unittest discover -s tests -v
```

GitHub Actions runs the same checks for pushes and pull requests to `master`.

## Upstream and licensing

Adwisp is a fork of [tomasklaen/uosc](https://github.com/tomasklaen/uosc). The fork's existing project notes identify the upstream code as LGPL-2.1; see [LICENSE](LICENSE) for the license identifier and canonical license text. Preserve upstream attribution when redistributing modified or unmodified portions.
