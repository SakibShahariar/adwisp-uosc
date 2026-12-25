#!/usr/bin/env bash
set -euo pipefail

mpv_config_dir="${MPV_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/mpv}"
script_opts_dir="$mpv_config_dir/script-opts"
generated_file="${ADWISP_MATUGEN_OUTPUT:-$script_opts_dir/adwisp-colors.generated.conf}"
target_file="$script_opts_dir/uosc.conf"
socket="${MPV_IPC_SOCKET:-$mpv_config_dir/mpv.sock}"
lock_dir="$script_opts_dir/.adwisp-matugen.lock"

if [[ ! -f "$generated_file" || ! -r "$generated_file" ]]; then
    printf 'Adwisp Matugen output is missing or unreadable: %s\n' "$generated_file" >&2
    exit 1
fi

mkdir -p "$script_opts_dir"

tmp_file=""
lock_owned=0
cleanup() {
    if [[ -n "$tmp_file" ]]; then rm -f "$tmp_file"; fi
    if (( lock_owned )); then rmdir "$lock_dir" 2>/dev/null || true; fi
}
trap cleanup EXIT

# Serialize palette merges/reloads. Prefer flock; use an atomic mkdir lock
# on systems without it. A stale mkdir lock is deliberately not auto-deleted.
if command -v flock >/dev/null 2>&1; then
    exec 9>"$script_opts_dir/.adwisp-matugen.lockfile"
    flock -x 9
else
    if ! mkdir "$lock_dir" 2>/dev/null; then
        printf 'Another Adwisp Matugen reload is running (or a stale lock exists): %s\n' "$lock_dir" >&2
        exit 1
    fi
    lock_owned=1
fi

# Validate the generated palette before touching the active configuration.
# Exactly one color and opacity declaration are expected; color entries must
# be unique six-digit hex values and all core uosc roles must be present.
if ! awk '
    BEGIN { colors = 0; opacities = 0; invalid = 0 }
    /^color=/ {
        colors++
        line = substr($0, 7)
        count = split(line, entries, ",")
        for (i = 1; i <= count; i++) {
            split(entries[i], pair, "=")
            if (pair[1] !~ /^[a-z_]+$/ || length(pair[2]) != 6 || pair[2] ~ /[^[:xdigit:]]/ || seen[pair[1]]++) invalid = 1
        }
        for (i = 1; i <= count; i++) {
            split(entries[i], pair, "=")
            present[pair[1]] = 1
        }
        if (!present["foreground"] || !present["background"] || !present["foreground_text"] ||
            !present["background_text"] || !present["curtain"] || !present["success"] ||
            !present["error"] || !present["match"]) invalid = 1
        next
    }
    /^opacity=/ {
        opacities++
        line = substr($0, 8)
        count = split(line, entries, ",")
        for (i = 1; i <= count; i++) {
            split(entries[i], pair, "=")
            if (pair[1] !~ /^[a-z_]+$/ || pair[2] !~ /^0([.][0-9]+)?$|^1([.]0+)?$/) invalid = 1
        }
        next
    }
    /^[[:space:]]*#/ || /^[[:space:]]*$/ { next }
    { invalid = 1 }
    END { exit !(colors == 1 && opacities == 1 && !invalid) }
' "$generated_file"; then
    printf 'Adwisp Matugen output failed validation; active uosc.conf was not changed.\n' >&2
    exit 1
fi

tmp_file="$(mktemp "$script_opts_dir/uosc.conf.XXXXXX")"
backup_file="$target_file.bak"

if [[ -f "$target_file" ]]; then
    awk '!/^(color|opacity)=/' "$target_file" > "$tmp_file"
fi
cat "$generated_file" >> "$tmp_file"

# Preserve the previous configuration, then atomically replace the target.
if [[ -f "$target_file" ]]; then
    cp -p "$target_file" "$backup_file"
fi
mv "$tmp_file" "$target_file"
tmp_file=""

if [[ ! -S "$socket" ]]; then
    printf 'Adwisp colors saved; no mpv IPC socket at %s (reload on next launch).\n' "$socket"
    exit 0
fi

if ! command -v socat >/dev/null 2>&1; then
    printf 'Adwisp colors saved, but socat is unavailable; install socat to request a live reload.\n' >&2
    exit 0
fi

ipc_request() {
    printf '%s\n' "$1" | socat -T 2 - "UNIX-CONNECT:$socket" 2>/dev/null || true
}

before_response="$(ipc_request '{"command":["get_property","user-data/uosc/reload-generation"],"request_id":84720}')"
before="$(sed -nE 's/.*"data"[[:space:]]*:[[:space:]]*([0-9]+).*/\1/p' <<<"$before_response" | tail -n 1)"
before="${before:-0}"

response="$(ipc_request '{"command":["script-message-to","uosc","reload-options"],"request_id":84721}')"
if ! grep -Eq '"request_id"[[:space:]]*:[[:space:]]*84721' <<<"$response" ||
   ! grep -Eq '"error"[[:space:]]*:[[:space:]]*"success"' <<<"$response"; then
    printf 'Palette file was updated, but mpv did not accept the reload command. Previous config is backed up at %s.\n' "$backup_file" >&2
    exit 1
fi

# The IPC command acknowledgement only confirms dispatch. Wait for uosc's
# reload handler to finish and advance its generation property.
applied=0
for attempt in {1..10}; do
    sleep 0.2
    current_response="$(ipc_request '{"command":["get_property","user-data/uosc/reload-generation"],"request_id":84722}')"
    current="$(sed -nE 's/.*"data"[[:space:]]*:[[:space:]]*([0-9]+).*/\1/p' <<<"$current_response" | tail -n 1)"
    if [[ "$current" =~ ^[0-9]+$ ]] && (( current > before )); then
        applied=1
        break
    fi
done
if (( ! applied )); then
    printf 'Palette file was saved, but uosc did not confirm applying the new options. Previous config is backed up at %s.\n' "$backup_file" >&2
    exit 1
fi

printf 'Adwisp palette validated, saved, and uosc confirmed an options reload.\n'
