#!/usr/bin/env bash
set -euo pipefail

mpv_config_dir="${MPV_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/mpv}"
script_opts_dir="$mpv_config_dir/script-opts"
generated_file="${ADWISP_MATUGEN_OUTPUT:-$script_opts_dir/adwisp-colors.generated.conf}"
target_file="$script_opts_dir/uosc.conf"
socket="${MPV_IPC_SOCKET:-$mpv_config_dir/mpv.sock}"

if [[ ! -f "$generated_file" ]]; then
    printf 'Adwisp Matugen output not found: %s\n' "$generated_file" >&2
    exit 1
fi

mkdir -p "$script_opts_dir"
tmp_file="$(mktemp "$script_opts_dir/uosc.conf.XXXXXX")"
cleanup() { rm -f "$tmp_file"; }
trap cleanup EXIT

if [[ -f "$target_file" ]]; then
    awk '!/^(color|opacity)=/' "$target_file" > "$tmp_file"
fi
cat "$generated_file" >> "$tmp_file"
mv "$tmp_file" "$target_file"
trap - EXIT

if [[ ! -S "$socket" ]]; then
    printf 'Adwisp colors updated; no mpv IPC socket at %s (reload on next launch).\n' "$socket"
    exit 0
fi

if ! command -v socat >/dev/null 2>&1; then
    printf 'Adwisp colors updated, but socat is unavailable; install socat to reload mpv live.\n' >&2
    exit 0
fi

printf '%s\n' '{"command":["script-message-to","uosc","reload-options"]}' |
    socat -T 1 - "UNIX-CONNECT:$socket" >/dev/null
