#!/usr/bin/env bash
# Builds the desktop app and installs it as ~/Applications/vigia.app (ad-hoc signed),
# so it opens from Spotlight, Launchpad or the Dock. Run it again to update the app.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
apps="${VIGIA_APPS_DIR:-$HOME/Applications}"
app="$apps/vigia.app"

cd "$root"
version="$(sed -n 's/^ *version: "\(.*\)"/\1/p' desktop/package.blood | head -1)"
mkdir -p build "$apps"
# The packages of package.lock, the first time.
blood pkg fetch
blood build vigia.desktop.main -o build/vigia-desktop

stage="$(mktemp -d "$apps/.vigia.app.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/Contents/MacOS" "$stage/Contents/Resources"
cp build/vigia-desktop "$stage/Contents/MacOS/vigia-desktop"
cp desktop/resources/AppIcon.icns "$stage/Contents/Resources/AppIcon.icns"
cat > "$stage/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>local.vigia.desktop</string>
  <key>CFBundleName</key><string>vigia</string>
  <key>CFBundleDisplayName</key><string>vigia</string>
  <key>CFBundleExecutable</key><string>vigia-desktop</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${version}</string>
  <key>CFBundleVersion</key><string>${version}</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>es</string></array>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$stage" >/dev/null

# Swap the bundle in; a running copy keeps its old executable until it quits.
rm -rf "${app:?}"
mv "$stage" "$app"
trap - EXIT
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app" || true
echo "Installed $app (vigia-desktop $version)."
