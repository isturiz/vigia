#!/usr/bin/env bash
# Builds the command line and installs it as ~/.local/bin/vigia. `vigia service install` runs
# the service from there. To update it, run this and that again.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
bin="${VIGIA_BIN_DIR:-$HOME/.local/bin}"

cd "$root"
mkdir -p build "$bin"
# The packages of package.lock, the first time.
blood pkg fetch
blood build vigia.cli.main -o build/vigia

# In place at once: a running service keeps the file it started from.
stage="$(mktemp "$bin/.vigia.XXXXXX")"
trap 'rm -f "$stage"' EXIT
cp build/vigia "$stage"
chmod 755 "$stage"
mv "$stage" "$bin/vigia"
trap - EXIT
echo "Installed $bin/vigia ($("$bin/vigia" --version))."
