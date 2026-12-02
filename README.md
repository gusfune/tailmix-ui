# Tailmix UI

A macOS menu bar app and settings window for tailmix.

## How it talks to tailmix

The app runs `/usr/local/bin/tailmix` and decodes its `--json` output. It polls `tailmix status` and `tailmix update status` every 5 seconds. The daemon socket at `/var/run/tailmix/tailmixd.sock` speaks HTTP, but its API is not documented, so the app uses the CLI.

Reads run as your user. Writes (enable, disable, routes, DNS, updates) need root, because `tailmixd` rejects them with `tailmix management commands require root`.

Changes stay locked until you click the padlock at the bottom of the menu or the window. A change made while locked opens the password prompt and is not applied. To unlock, the app asks for your password once and installs `/etc/sudoers.d/tailmix-ui` for 5 minutes. The rule lets your user run `tailmix up`, `down`, `profiles`, `routes`, `dns` and `update` through `sudo -n` with no password. `visudo` checks the rule before the app installs it. A root timer deletes the rule after 5 minutes. The app also deletes it when you click the lock icon again, on "Quit", and at launch, so a rule left after a reboot does not stay.

## Run

```
scripts/bundle.sh
open TailmixUI.app
```

Start the app with `open`. A process started from a background session, such as an agent shell, cannot show the password dialog, and every write fails with error `-60007`.
