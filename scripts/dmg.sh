#!/bin/sh
# Builds dist/Tailmix-<version>.dmg with the app and an Applications link.
#
# SIGN_IDENTITY   Developer ID Application identity. Without it the DMG is ad hoc and unsigned.
# NOTARY_PROFILE  notarytool keychain profile. With SIGN_IDENTITY, the DMG is notarized and stapled.
# VERSION         Default 0.2.0.
set -eu
cd "$(dirname "$0")/.."
version="${VERSION:-0.2.0}"

scripts/bundle.sh

mkdir -p dist
dmg="dist/Tailmix-$version.dmg"
staging="$(mktemp -d)"
cp -R TailmixUI.app "$staging/Tailmix.app"
ln -s /Applications "$staging/Applications"
rm -f "$dmg"
hdiutil create -volname "Tailmix $version" -srcfolder "$staging" -fs HFS+ -format UDZO -ov "$dmg" >/dev/null
rm -rf "$staging"

if [ -n "${SIGN_IDENTITY:-}" ]; then
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$dmg"
  if [ -n "${NOTARY_PROFILE:-}" ]; then
    xcrun notarytool submit "$dmg" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$dmg"
  fi
fi
echo "Built $dmg"
