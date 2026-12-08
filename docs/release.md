# Release

`scripts/dmg.sh` builds `dist/Tailmix-<version>.dmg`, which holds the app and a link to `/Applications`. With `SIGN_IDENTITY` and `NOTARY_PROFILE`, the script signs the app with the hardened runtime, signs the DMG, sends it to the Apple notary service, and staples the ticket. Without them, the DMG holds an ad hoc build, and Gatekeeper blocks it on other Macs.

1. Install the "Developer ID Application: Duck & Rubber Duck Ltd (6GXPRAUH42)" certificate in the keychain.
2. Store the notary credentials once. The command asks for an app-specific password from account.apple.com:

```
xcrun notarytool store-credentials tailmix-notary --apple-id <apple-id> --team-id 6GXPRAUH42
```

3. Build, sign, and notarize:

```
VERSION=0.3.0 \
SIGN_IDENTITY="Developer ID Application: Duck & Rubber Duck Ltd (6GXPRAUH42)" \
NOTARY_PROFILE=tailmix-notary \
scripts/dmg.sh
```

4. Check the result:

```
spctl -a -t open --context context:primary-signature -v dist/Tailmix-0.3.0.dmg
shasum -a 256 dist/Tailmix-0.3.0.dmg
```

5. After the release PR merges into `main`, publish the release with the DMG and its SHA-256 in the notes:

```
git checkout main && git pull
gh release create v0.3.0 dist/Tailmix-0.3.0.dmg --title 0.3.0 --notes-file notes.md
```
