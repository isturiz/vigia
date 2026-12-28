#!/usr/bin/env bash
# Tries this vigia on a copy of what the installed one knows, without touching the original:
#
#   scripts/try.sh              open the window; closing it stops everything
#   scripts/try.sh status       run one command, here `vigia status`
#
# The copy starts with the AI and the schedule off. It stays in ~/.vigia-try (or
# VIGIA_TRY_DIR) for the next time: delete the folder to start again.
#
# Fixes are the exception: they change this Mac.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
dir="${VIGIA_TRY_DIR:-$HOME/.vigia-try}"
state="${XDG_STATE_HOME:-$HOME/.local/state}/vigia/state.db"
config="${XDG_CONFIG_HOME:-$HOME/.config}/vigia/config.toml"
cli="$root/build/vigia"
app="$root/build/vigia-desktop"

cd "$root"
# The packages of package.lock, the first time.
if [ ! -x "$cli" ] || [ ! -x "$app" ]; then
    mkdir -p "$root/build"
    blood pkg fetch
fi
[ -x "$cli" ] || blood build vigia.cli.main -o "$cli"
[ -x "$app" ] || blood build vigia.desktop.main -o "$app"

export VIGIA_STATE_DIR="$dir" VIGIA_CONFIG="$dir/config.toml" VIGIA_SOCKET="$dir/vigia.sock"

# Left once the copy is whole and its AI is off: an attempt cut short starts again.
ready="$dir/try.ready"
if [ ! -f "$ready" ]; then
    if [ -d "$dir" ] && [ -n "$(ls -A "$dir")" ] && [ ! -f "$dir/try.log" ]; then
        echo "$dir has something else; name another folder with VIGIA_TRY_DIR" >&2
        exit 1
    fi
    mkdir -p -m 700 "$dir"
    : >"$dir/try.log"
    # Not `mode=ro`: SQLite cannot open a database in WAL mode that way while it has no `-wal`,
    # as when the service has just started.
    if [ -f "$state" ]; then sqlite3 "file:$state?mode=rw" ".backup '$dir/state.db'"; fi
    if [ -f "$config" ]; then cp "$config" "$VIGIA_CONFIG"; fi
fi

# Another window or command may have it running already.
if ! "$cli" runs -n 1 >/dev/null 2>&1; then
    "$cli" serve --no-scheduler >"$dir/try.log" 2>&1 &
    server=$!
    trap 'kill "$server" 2>/dev/null; wait "$server" 2>/dev/null || true' EXIT
    for _ in $(seq 50); do
        if [ -S "$VIGIA_SOCKET" ] || ! kill -0 "$server" 2>/dev/null; then break; fi
        sleep 0.1
    done
    if [ ! -S "$VIGIA_SOCKET" ]; then
        cat "$dir/try.log" >&2
        exit 1
    fi
fi
if [ ! -f "$ready" ]; then
    "$cli" settings set agent.enabled false >/dev/null
    : >"$ready"
fi

if [ $# -gt 0 ]; then "$cli" "$@"; else "$app"; fi
