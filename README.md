# Tailmix UI

A macOS menu bar app and settings window for tailmix, the tool that runs several Tailscale profiles on one host. Use it to start and stop tailmix, enable and disable profiles, and manage routes, DNS routes, and updates without the terminal.

Tailmix UI is not affiliated with tailmix or Tailscale.

## Features

- Menu bar switch to run `tailmix up` and `tailmix down`.
- One switch per profile to enable or disable it.
- A settings window with pages for profiles, IP routes, DNS routes, updates, backup, and an About page.
- Per profile: accept all routes, accept all DNS routes, and restart.
- Bind and unbind IP prefixes and DNS domains to a profile.
- Automatic update settings, update check, and update install.
- Export and import of the rules to a JSON file, for backup.

## Requirements

- macOS 14 or later.
- tailmix installed at `/usr/local/bin/tailmix`, with `tailmixd` running.
- An administrator account, for changes.
- Xcode or the Swift 6 toolchain, to build.

## Build and run

```
scripts/bundle.sh
open TailmixUI.app
```

`scripts/bundle.sh` builds a release binary and puts it in `TailmixUI.app`, with the bundle identifier `com.duckrubberduck.tailmixui`. It renders the app icon from `icon.svg` with `scripts/make-icon.swift`. Without `SIGN_IDENTITY`, it signs the bundle ad hoc.

## Release a DMG

`scripts/dmg.sh` builds `dist/Tailmix-<version>.dmg`, which holds the app and a link to `/Applications`. Without credentials, the DMG holds an ad hoc build, and Gatekeeper blocks it on other Macs.

To publish a signed and notarized DMG:

1. In the Apple Developer account, create a "Developer ID Application" certificate and install it in your keychain.
2. Store notary credentials once: `xcrun notarytool store-credentials tailmix-notary --apple-id <apple-id> --team-id <team-id>`.
3. Run the script:

```
VERSION=0.2.0 \
SIGN_IDENTITY="Developer ID Application: Duck & Rubber Duck Ltd (<team-id>)" \
NOTARY_PROFILE=tailmix-notary \
scripts/dmg.sh
```

The script signs the app with the hardened runtime, signs the DMG, sends it to the Apple notary service, and staples the ticket.

Start the app with `open` or from Finder. A process started from a background session, such as an agent shell, cannot show the password dialog, and every change fails with error `-60007`.

## Make changes

Changes stay locked when the app starts. While locked, the switches in the menu are disabled. To unlock, click the padlock at the bottom of the menu or the window, then enter your password. Changes stay unlocked for 5 minutes. To lock before that, click the padlock again. In the settings window, a change made while the app is locked opens the password prompt and is not applied.

## Back up rules

On the Backup page, Export writes the rules to a JSON file. The file holds the accept-all settings of each profile, the IP and DNS bindings, and the configured search domains. It does not hold profiles, auth state, the exit node, or update settings. Rules are keyed by profile name, so the file imports on a different Mac with the same profile names.

Import shows the changes before it applies them, and needs the unlocked state. Import adds and changes rules. It does not remove a rule that is not in the file. A rule for a profile that does not exist on this Mac is skipped. When a change fails, the changes before it stay applied, and a second import applies the rest.

## How it works

The app runs `/usr/local/bin/tailmix` and decodes its `--json` output. It polls `tailmix status` and `tailmix update status` every 5 seconds. The daemon socket at `/var/run/tailmix/tailmixd.sock` uses HTTP, but its API is not documented, so the app uses the CLI.

Reads run as your user. `tailmixd` accepts changes from root only, and rejects other callers with `tailmix management commands require root`.

When you unlock, the app installs the sudoers rule `/etc/sudoers.d/tailmix-ui` through the macOS administrator prompt. `visudo` checks the rule before the app installs it. The rule lets your user run `tailmix up`, `down`, `profiles`, `routes`, `dns` and `update` through `sudo -n` with no password. It does not cover `tailmix ts`. A root timer deletes the rule after 5 minutes. The app also deletes it when you lock, when you quit, and at launch, so a rule that a reboot left behind does not stay.

While the app is unlocked, any process that runs as your user can run the commands in the rule without a password.

## License

Copyright © 2026 Duck & Rubber Duck Ltd. Tailmix UI is free software under the GNU Affero General Public License v3.0. See `LICENSE`.
