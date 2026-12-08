#!/bin/sh
# Builds TailmixUI.app. Launch it with `open` so it runs in the GUI session,
# which macOS requires before it shows the administrator password dialog.
#
# SIGN_IDENTITY  codesign identity, for example "Developer ID Application: Duck & Rubber Duck Ltd (TEAMID)".
#                Default "-" signs ad hoc.
# VERSION        CFBundleShortVersionString. Default 0.3.0.
set -eu
cd "$(dirname "$0")/.."
identity="${SIGN_IDENTITY:--}"
version="${VERSION:-0.3.0}"

swift build -c release
app=TailmixUI.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
cp .build/release/TailmixUI "$app/Contents/MacOS/TailmixUI"
sparkle="$app/Contents/Frameworks/Sparkle.framework"
ditto .build/release/Sparkle.framework "$sparkle"
# The XPC services are only for sandboxed apps.
rm -rf "$sparkle/Versions/B/XPCServices"
otool -l "$app/Contents/MacOS/TailmixUI" | grep -q '@executable_path/../Frameworks' ||
  install_name_tool -add_rpath @executable_path/../Frameworks "$app/Contents/MacOS/TailmixUI"

iconset="$(mktemp -d)/AppIcon.iconset"
swift scripts/make-icon.swift icon.svg "$iconset"
iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"
rm -rf "$(dirname "$iconset")"

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>TailmixUI</string>
  <key>CFBundleIdentifier</key><string>com.duckrubberduck.tailmixui</string>
  <key>CFBundleName</key><string>Tailmix</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>© 2026 Duck &amp; Rubber Duck Ltd</string>
  <key>SUFeedURL</key><string>https://github.com/gusfune/tailmix-ui/releases/latest/download/appcast.xml</string>
  <key>SUPublicEDKey</key><string>ykrh/YlIvTJ8QqU3RsDN07lmDZrtY1wiX+GzlhSUbLI=</string>
  <key>SUEnableAutomaticChecks</key><true/>
</dict>
</plist>
PLIST

sign() {
  if [ "$identity" = "-" ]; then
    codesign --force --sign - "$1"
  else
    # Notarization requires the hardened runtime and a secure timestamp.
    codesign --force --options runtime --timestamp --sign "$identity" "$1"
  fi
}
# Inside out: a nested binary signed after its container breaks the container's seal.
sign "$sparkle/Versions/B/Autoupdate"
sign "$sparkle/Versions/B/Updater.app"
sign "$sparkle"
sign "$app"
echo "Built $app"
