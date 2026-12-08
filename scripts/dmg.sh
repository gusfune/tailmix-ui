#!/bin/sh
# Builds dist/Tailmix-<version>.dmg with the app and an Applications link.
#
# SIGN_IDENTITY   Developer ID Application identity. Without it the DMG is ad hoc and unsigned.
# NOTARY_PROFILE  notarytool keychain profile. With SIGN_IDENTITY, the DMG is notarized and stapled,
#                 and dist/appcast.xml is generated for Sparkle.
# NOTES_FILE      Markdown release notes for the update window. Required with NOTARY_PROFILE.
# VERSION         Default 0.3.0.
set -eu
cd "$(dirname "$0")/.."
version="${VERSION:-0.3.0}"
if [ -n "${NOTARY_PROFILE:-}" ] && [ ! -f "${NOTES_FILE:-}" ]; then
  echo "NOTES_FILE must name the release notes file when NOTARY_PROFILE is set" >&2
  exit 1
fi

scripts/bundle.sh

mkdir -p dist
# generate_appcast reads every archive in dist/, and the feed must hold only this release.
rm -f dist/*.dmg dist/*.md dist/appcast.xml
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
    # After stapling: the staple changes the DMG, which would void the EdDSA signature.
    cp "$NOTES_FILE" "dist/Tailmix-$version.md"
    .build/artifacts/sparkle/Sparkle/bin/generate_appcast --embed-release-notes \
      --download-url-prefix "https://github.com/gusfune/tailmix-ui/releases/download/v$version/" dist/
  fi
fi
echo "Built $dmg"
