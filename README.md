# Tailmix UI

Tailmix UI is a macOS menu bar app for tailmix, the tool that runs several Tailscale profiles on one Mac. Use it to start and stop tailmix, turn profiles on and off, and manage routes, DNS routes, and updates without the terminal.

Tailmix UI is not affiliated with tailmix or Tailscale.

## Requirements

- macOS 14 or later.
- tailmix installed at `/usr/local/bin/tailmix`, with `tailmixd` running.
- An administrator account, to make changes.

## Install

1. Download the latest `Tailmix-<version>.dmg` from the [releases page](https://github.com/gusfune/tailmix-ui/releases).
2. Open the DMG and drag Tailmix to the Applications folder.
3. Open Tailmix from Applications. A network icon appears in the menu bar.

Apple notarizes the app, so it opens without a Gatekeeper warning.

## First launch

At the first launch, Tailmix UI asks if it can send crash reports. Click Share Reports to help find bugs, or Don't Share to keep telemetry off. Telemetry stays off until you agree.

## Menu bar

Click the network icon to open the menu. The icon shows a slash when tailmix is down.

- The top switch starts and stops tailmix.
- Each profile has its own switch, with its tailnet and state below the name.
- The padlock locks and unlocks changes.
- Check for Updates… looks for a new version of the app. Privacy Policy opens `PRIVACY.md`.
- Settings… opens the settings window. Quit locks changes and closes the app.

## Lock and unlock

Changes stay locked when the app starts. While locked, the switches in the menu are disabled.

To unlock, click the padlock and enter your password. Changes stay unlocked for 5 minutes. To lock before that, click the padlock again.

Caution: while the app is unlocked, any process that runs as your user can run tailmix commands without a password.

## Settings window

The settings window has these pages:

- **Profiles**: turn each profile on or off, accept all routes, accept all DNS routes, and restart a profile.
- **IP routes**: bind an IP prefix, such as `10.0.0.0/8`, to a profile, and unbind it.
- **DNS routes**: bind a domain, such as `corp.example.com`, to a profile, and unbind it.
- **tailmix updates**: see the installed and available tailmix versions, turn automatic updates on or off, check for an update, and install it.
- **Backup**: export the rules to a JSON file and import them later.
- **Privacy**: turn crash reports on or off, and copy your install ID.
- **About**: app and tailmix versions, license, Check for Updates…, and automatic update checks.

## Update the app

Tailmix UI checks GitHub for a new version once a day. When one exists, a window shows the release notes. Click Install Update; the app downloads the update, checks its signature, and restarts. To check now, click Check for Updates… in the menu or in Settings > About. To stop automatic checks, turn off "Check for updates automatically" in Settings > About.

## Back up rules

On the Backup page, click Export to write the rules to a JSON file. The file holds the accept-all settings of each profile, the IP and DNS bindings, and the search domains. It does not hold profiles, sign-in state, the exit node, or update settings.

To restore, unlock changes, click Import, and select the file. The app shows the changes before it applies them. Import adds and changes rules. It does not remove a rule that is not in the file.

Rules use profile names. A rule for a profile that does not exist on this Mac is skipped. If a change fails, the changes before it stay applied. Import the file again to apply the rest.

## Privacy

Crash reports go to Sentry only after you agree. A report holds the app version, the macOS version, the Mac model, the stack trace, timings, and a random install ID. It does not hold your name, IP address, host name, profiles, routes, or domains. To change your choice, open Settings > Privacy.

To delete your reports, turn off sharing in Settings > Privacy and email the install ID shown there to privacy@duckrubberduck.com. See [PRIVACY.md](PRIVACY.md) for the full policy.

## Troubleshooting

If every change fails with error `-60007`, start the app from Finder or with `open`. macOS shows the password dialog only to apps that run in your login session.

If the menu shows no profiles, check that tailmix is at `/usr/local/bin/tailmix` and that `tailmixd` runs.

## License

Copyright © 2026 Duck & Rubber Duck Ltd. Tailmix UI is free software under the GNU Affero General Public License v3.0. See `LICENSE`.
