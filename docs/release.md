# Release

`scripts/dmg.sh` builds `dist/Tailmix-<version>.dmg`, which holds the app and a link to `/Applications`. With `SIGN_IDENTITY` and `NOTARY_PROFILE`, the script signs the app with the hardened runtime, signs the DMG, sends it to the Apple notary service, and staples the ticket. It then writes `dist/appcast.xml`, the Sparkle update feed. Without them, the DMG holds an ad hoc build, Gatekeeper blocks it on other Macs, and the script writes no feed.

The app reads the feed from `releases/latest/download/appcast.xml`, so each GitHub release must hold its own `appcast.xml`. `VERSION` must be higher than the last release: Sparkle compares `CFBundleVersion` and offers nothing for an equal value.

## Update signing key

Sparkle checks each update with an EdDSA signature. The private key is in the login keychain of the release Mac, and the public key is `SUPublicEDKey` in `scripts/bundle.sh`.

Caution: if the private key is lost, no installed app accepts an update again. Users must then install a new build by hand.

Back up the key to a file and keep it in the password manager:

```
.build/artifacts/sparkle/Sparkle/bin/generate_keys -x sparkle-private-key
```

To restore it on another Mac, run `generate_keys -f sparkle-private-key`.

## Steps

1. Install the "Developer ID Application: Duck & Rubber Duck Ltd (6GXPRAUH42)" certificate in the keychain.
2. Store the notary credentials once. The command asks for an app-specific password from account.apple.com:

```
xcrun notarytool store-credentials tailmix-notary --apple-id <apple-id> --team-id 6GXPRAUH42
```

3. Write the release notes in markdown to `notes.md`. Then build, sign, notarize, and write the feed. macOS can ask once for keychain access to the Sparkle key. Click Always Allow:

```
VERSION=0.3.0 \
SIGN_IDENTITY="Developer ID Application: Duck & Rubber Duck Ltd (6GXPRAUH42)" \
NOTARY_PROFILE=tailmix-notary \
NOTES_FILE=notes.md \
scripts/dmg.sh
```

4. Check the result:

```
spctl -a -t open --context context:primary-signature -v dist/Tailmix-0.3.0.dmg
shasum -a 256 dist/Tailmix-0.3.0.dmg
grep -c '<item>' dist/appcast.xml
grep -o 'sparkle:edSignature\|sparkle:format="markdown"' dist/appcast.xml
```

The `grep -c` prints 1. The last command prints both `sparkle:edSignature` and `sparkle:format="markdown"`.

5. After the release PR merges into `main`, publish the release with the DMG, the feed, and the DMG's SHA-256 in the notes:

```
git checkout main && git pull
gh release create v0.3.0 dist/Tailmix-0.3.0.dmg dist/appcast.xml --title 0.3.0 --notes-file notes.md
```
