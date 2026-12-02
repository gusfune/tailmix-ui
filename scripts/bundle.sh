#!/bin/sh
# Builds TailmixUI.app. Launch it with `open` so it runs in the GUI session,
# which macOS requires before it shows the administrator password dialog.
set -eu
cd "$(dirname "$0")/.."
swift build -c release
app=TailmixUI.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp .build/release/TailmixUI "$app/Contents/MacOS/TailmixUI"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>TailmixUI</string>
  <key>CFBundleIdentifier</key><string>com.duckrubberduck.tailmix</string>
  <key>CFBundleName</key><string>Tailmix</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
echo "Built $app"
