# Tailmix UI

A macOS menu bar app and settings window for tailmix, the tool that runs several Tailscale profiles on one host. Use it to start and stop tailmix, enable and disable profiles, and manage routes, DNS routes, and updates without the terminal.

Tailmix UI is not affiliated with tailmix or Tailscale.

## Features

- Menu bar switch to run `tailmix up` and `tailmix down`.
- One switch per profile to enable or disable it.
- A settings window with pages for profiles, IP routes, DNS routes, updates, and an About page.
- Per profile: accept all routes, accept all DNS routes, and restart.
- Bind and unbind IP prefixes and DNS domains to a profile.
- Automatic update settings, update check, and update install.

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

`scripts/bundle.sh` builds a release binary and puts it in `TailmixUI.app`, with the bundle identifier `com.duckrubberduck.tailmix`. It signs the bundle ad hoc.

Start the app with `open` or from Finder. A process started from a background session, such as an agent shell, cannot show the password dialog, and every change fails with error `-60007`.

## Make changes

Changes stay locked when the app starts. To unlock, click the padlock at the bottom of the menu or the window, then enter your password. Changes stay unlocked for 5 minutes. To lock before that, click the padlock again. A change made while the app is locked opens the password prompt and is not applied.

## How it works

The app runs `/usr/local/bin/tailmix` and decodes its `--json` output. It polls `tailmix status` and `tailmix update status` every 5 seconds. The daemon socket at `/var/run/tailmix/tailmixd.sock` uses HTTP, but its API is not documented, so the app uses the CLI.

Reads run as your user. `tailmixd` accepts changes from root only, and rejects other callers with `tailmix management commands require root`.

When you unlock, the app installs the sudoers rule `/etc/sudoers.d/tailmix-ui` through the macOS administrator prompt. `visudo` checks the rule before the app installs it. The rule lets your user run `tailmix up`, `down`, `profiles`, `routes`, `dns` and `update` through `sudo -n` with no password. It does not cover `tailmix ts`. A root timer deletes the rule after 5 minutes. The app also deletes it when you lock, when you quit, and at launch, so a rule that a reboot left behind does not stay.

While the app is unlocked, any process that runs as your user can run the commands in the rule without a password.

## License

Copyright © 2026 Gus Fune. Tailmix UI is free software under the GNU Affero General Public License v3.0. See `LICENSE`.
