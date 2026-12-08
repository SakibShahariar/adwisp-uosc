# Adwisp uosc

Adwisp is a libadwaita-inspired visual redesign of [uosc](https://github.com/tomasklaen/uosc) for mpv. It recreates the visual language of GTK4/libadwaita in mpv's ASS overlay system; it does not embed native GTK widgets.

## Design direction

- Calm, layered surfaces and consistent rounded geometry.
- Clear hierarchy and restrained hover, selected, and active states.
- Configurable semantic colors for surfaces, accent, destructive actions, muted text, and separators.
- User-provided palettes, including Matugen-generated colors; no palette is hard-coded.

## Fork notes

- Upstream base: uosc 5.11.0.
- Adwisp adds a transport-first control row, persistent top bar, playback history, local media library, and playback/settings panels.
- The project uses mpv's Lua 5.1 runtime and retains the upstream LGPL-2.1 licensing obligations.

## Installation

Install the entry point as a directory script at `mpv/scripts/uosc/main.lua`. Keep `elements/`, `lib/`, `bin/`, `intl/`, and `char-conv/` inside the same `uosc/` directory. Install `adwisp_features.lua` and `adwisp_panels.lua` directly in `mpv/scripts/`. See [README.md](README.md) for complete Linux, macOS, and Windows instructions.

Do not install `main.lua` as a flat `uosc.lua` file: its relative module imports require the directory-script layout.
