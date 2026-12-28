#!/usr/bin/env bash
# Opens the real window for a moment and drives it with a plan (see drive_window.m):
#
#   VIGIA_SOCKET=... tools/drive-window.sh OUT 'cmd:2:19;right:300:200;shot:actions;quit'
#
# OUT gets the pictures. The window acts on the service of VIGIA_SOCKET: use a test one.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
out="$(mkdir -p "$1" && cd "$1" && pwd)"
: "${VIGIA_SOCKET:?name the socket of a test service}"

clang -dynamiclib -fobjc-arc -framework AppKit -o "$root/build/drive_window.dylib" "$root/tools/drive_window.m"
DRIVE_OUT="$out" DRIVE_PLAN="$2" DYLD_INSERT_LIBRARIES="$root/build/drive_window.dylib" "$root/build/vigia-desktop"
