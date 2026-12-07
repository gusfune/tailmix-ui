# Plan: export and import of rules

## Goal

The user exports the tailmix rules to a JSON file and imports that file later, on the same Mac or on a different Mac. The file is a backup of the rules.

tailmix v0.1.24 has no export, import, or config-file command (`tailmix --help` lists `status`, `up`, `down`, `update`, `profiles`, `routes`, `exit-node`, `dns routes`, `dns search`, `wireguard`, `tailscale`, `ts`, `completion`, `version`, `help`). The app builds the backup from `tailmix status --json`.

## Scope of "rules"

A rule is user-set network policy that `tailmix status --json` reports:

- Per profile: `acceptAllRoutes` and `acceptAllDnsRoutes`.
- IP route bindings with `policy == "bound"` (`ipRoutes.bindings`).
- DNS route bindings with `policy == "bound"` (`dnsRoutes.bindings`). Automatic routes are not rules.
- Configured search domains (`searchDomains.desired`).

Out of scope: profiles themselves (they hold auth state), profile enablement, the exit node selection, and update settings.

## Verified CLI behaviour

Source: `tailmix routes help`, `tailmix dns routes help`, `tailmix dns search help`, and the flag strings in `/usr/local/bin/tailmix` (v0.1.24).

- `routes bind --profile <p> <prefix>...` and `dns routes bind --profile <p> <domain>...` exist.
- `routes unbind <prefix>... [--profile <expected-profile>]` and `dns routes unbind <domain>... [--profile <expected-profile>]` exist.
- `routes set` and `dns routes set --profile <p> --accept-all=<bool>` exist.
- `dns search add <domain>...` exists. It adds to the list and keeps the other domains.
- The binary describes `--replace` as "Replace conflicting bindings". "Conflicting" may include overlapping prefixes, so the app does not use `--replace`.

The sudoers rule from `TailmixCLI.unlock` covers `routes *` and `dns *`. It needs no change.

## File format

```json
{
  "format": "tailmix-ui-rules",
  "version": 1,
  "exportedAt": "2026-12-07T10:00:00Z",
  "tailmixVersion": "0.1.24",
  "profiles": [{ "name": "work", "acceptAllRoutes": false, "acceptAllDnsRoutes": true }],
  "ipBindings": [{ "prefix": "10.0.0.0/8", "profile": "work" }],
  "dnsBindings": [{ "domain": "corp.example.com", "profile": "work" }],
  "searchDomains": ["corp.example.com"]
}
```

The file keys rules by profile name, because profile IDs differ between hosts. The default file name is `tailmix-rules-<yyyy-MM-dd>.json`. Both coders use `.iso8601` dates and the encoder uses `[.prettyPrinted, .sortedKeys]`.

Field rules:

- `format`, `version`, `exportedAt`, `profiles`, `ipBindings`, `dnsBindings`, and `searchDomains` are required. The arrays can be empty.
- `tailmixVersion` is optional. Export omits it when `store.update` is nil.
- A profile flag is optional. Export omits a flag that status reports as nil. Import does not change a flag that the file omits.
- Export writes nil status collections (`ipRoutes`, `bindings`, `desired`) as empty arrays.

## Swift shapes

`Sources/TailmixUI/RulesBackup.swift` (Create):

```swift
struct RulesBackup: Codable, Equatable {
  struct ProfileRules: Codable, Equatable { let name: String; let acceptAllRoutes: Bool?; let acceptAllDnsRoutes: Bool? }
  struct IPBinding: Codable, Equatable { let prefix: String; let profile: String }
  struct DNSBinding: Codable, Equatable { let domain: String; let profile: String }

  var format = "tailmix-ui-rules"
  var version = 1
  let exportedAt: Date
  let tailmixVersion: String?
  let profiles: [ProfileRules]
  let ipBindings: [IPBinding]
  let dnsBindings: [DNSBinding]
  let searchDomains: [String]

  init(status: TailmixStatus, tailmixVersion: String?, now: Date)
  static func decode(_ data: Data) throws -> RulesBackup   // throws TailmixError
  func encoded() throws -> Data
}

enum ImportChange: Equatable, Hashable {
  case acceptAllRoutes(profile: String, isOn: Bool)
  case acceptAllDNS(profile: String, isOn: Bool)
  case bindRoute(profile: String, prefix: String, from: String?)   // from: profile that holds it now
  case bindDNS(profile: String, domain: String, from: String?)
  case addSearchDomain(String)

  var commands: [[String]]   // a move is an unbind, then a bind
  var label: String          // one line for the preview sheet
}

struct SkippedRule: Equatable { let rule: String; let reason: String }

struct ImportPlan: Equatable {
  let changes: [ImportChange]
  let skipped: [SkippedRule]
  init(backup: RulesBackup, status: TailmixStatus)
}

struct ImportResult: Equatable { let applied: Int; let total: Int; let error: String? }

enum ImportOutcome: Equatable {
  case busy                    // another import or change runs
  case statusFailed(String)    // the fresh status read failed; nothing ran
  case changed(ImportPlan)     // the fresh plan differs from the preview; nothing ran
  case done(ImportResult)
}
```

`RulesBackup.decode` runs in two stages, so a newer file gets the right message:

1. Decode `struct Header: Decodable { let format: String; let version: Int }`. On failure, or when `format != "tailmix-ui-rules"`, or when `version < 1`, throw "This file is not a Tailmix UI rules file."
2. When `version > 1`, throw "This file needs a newer Tailmix UI."
3. Decode `RulesBackup`. On failure, throw "The rules file is damaged: <DecodingError description>."
4. Validate. When a profile name, a prefix, or a domain occurs twice in its array, throw "The rules file lists <value> twice." A file with an error applies nothing.

## Import behaviour

Import merges. It adds or changes each rule in the file and does not remove a rule that is not in the file.

`ImportPlan.init` compares the file with the current status:

| File rule | Current state on this Mac | Result |
| --- | --- | --- |
| Any rule | Profile not in `status.profiles` | Skipped: "profile <name> does not exist" |
| Flag | Same value | No change |
| Flag | Different value or nil | `acceptAllRoutes` or `acceptAllDNS` change |
| IP binding | `bound` to the same profile | No change |
| IP binding | `bound` to a different profile | `bindRoute` with `from` |
| IP binding | Absent, or present with a policy other than `bound` | `bindRoute` with `from: nil` |
| DNS binding | `bound` to the same profile | No change |
| DNS binding | `bound` to a different profile | `bindDNS` with `from` |
| DNS binding | Absent, or only an automatic route | `bindDNS` with `from: nil` |
| Search domain | In `searchDomains.desired` | No change |
| Search domain | Not in `searchDomains.desired` | `addSearchDomain` |

Change order: flags, IP bindings, DNS bindings, search domains. Within a group, the file order is kept.

Commands, one rule at a time. Each argument array comes from `TailmixCommand` (see Code changes), so the store and the import use one source:

- `acceptAllRoutes`: `["routes", "set", "--profile", p, "--accept-all=<bool>"]`
- `acceptAllDNS`: `["dns", "routes", "set", "--profile", p, "--accept-all=<bool>"]`
- `bindRoute` with `from`: `["routes", "unbind", prefix, "--profile", from]`, then `["routes", "bind", "--profile", p, prefix]`
- `bindRoute` without `from`: the bind only.
- `bindDNS`: the same shape under `["dns", "routes", ...]`.
- `addSearchDomain`: `["dns", "search", "add", domain]`

A typical file holds tens of rules, and each command is one `sudo -n` process, so one command per rule is fast enough and keeps the preview, the count, and the commands in step.

## User flow

1. The Backup pane has an Export button and an Import button.
2. Export and Import are disabled while `store.status` is nil. Export works while locked, because it only reads. It opens `NSSavePanel` and writes `RulesBackup.encoded()`.
3. Import opens `NSOpenPanel` for one `.json` file, decodes it, and builds an `ImportPlan` from `store.status`.
4. An export write error or an import decode error shows in an alert in `BackupPane`, from view state. The alert text is the error's `localizedDescription`.
5. The preview sheet lists `changes` by label and `skipped` with the reason. With no changes, it shows "All rules in the file are already set." and only a Close button.
6. The sheet has Apply, Cancel, and the existing `LockBar`. Apply is disabled while `store.unlockedUntil == nil` or `store.isBusy`.
7. On Apply, the sheet calls `await store.apply(preview: plan, backup: backup)` and shows the outcome in the sheet until the user closes it:
   - `.busy`: no message. Apply is disabled while `isBusy`, so this occurs only on a double click.
   - `.statusFailed`: "Cannot read the tailmix status: <error>. Nothing was changed."
   - `.changed(new)`: the sheet shows `new` with the note "The rules changed. Check the list and click Apply again."
   - `.done` with no error: "Applied <n> changes."
   - `.done` with an error: "<tailmix error> (<n> of <m> changes applied). Import again to apply the rest."

The outcome lives in the sheet's own state, so `refresh()` and the 5-second poll do not clear it. The poll can still change `store.lastError` during an import, as it does today.

## Store

`TailmixStore.apply(preview: ImportPlan, backup: RulesBackup) async -> ImportOutcome` (Modify `TailmixStore.swift`). The store is `@MainActor`, so the guard and the flag set run before the first `await`:

- Returns `.busy` when `isBusy` is true. Otherwise sets `isBusy = true` and clears it with `defer`. The reservation covers the status read, the commands, and the final refresh.
- Reads a fresh status with `readStatus()` and assigns it to `status`. On error, returns `.statusFailed` and runs no command.
- Builds `ImportPlan(backup:status:)` from the fresh status. When it differs from `preview`, returns `.changed`.
- Runs each change's commands in order with `write`. It stops at the first error.
- `applied` counts changes whose commands all succeeded. A move that fails after the unbind counts as not applied. The next import binds it again, because the prefix is then absent.
- Calls `await refresh()` once at the end, after success or failure, then returns `.done`.

`TailmixStore` gets `init(readStatus: @escaping @Sendable () async throws -> TailmixStatus = { try await TailmixCLI.read(TailmixStatus.self, "status") }, write: @escaping @Sendable ([String]) async throws -> Void = TailmixCLI.write)`. Only `apply` uses the two closures. `App.swift` keeps `TailmixStore()`, and tests pass fakes.

It has no lock check of its own, because the sheet disables Apply while locked. When the rule expired between the check and the run, `sudo -n` fails and the result shows that error.

## Code changes

Phase 1, model and tests. Check: `swift build` and `swift test` pass.

- `Sources/TailmixUI/RulesBackup.swift`: Create. The shapes above, the decode, and the plan logic.
- `Sources/TailmixUI/TailmixCLI.swift`: Modify. Add `enum TailmixCommand` with static functions that return `[String]`: `setAcceptAllRoutes`, `setAcceptAllDNS`, `bindRoute`, `unbindRoute`, `bindDNS`, `unbindDNS`, `addSearchDomain`.
- `Sources/TailmixUI/TailmixStore.swift`: Modify. The existing route and DNS methods call `TailmixCommand`. Their arguments do not change.
- `Package.swift`: Modify. Add `.testTarget(name: "TailmixUITests", dependencies: ["TailmixUI"])`. SwiftPM on macOS supports `@testable import` of an executable target.
- `Tests/TailmixUITests/RulesBackupTests.swift`: Create. Uses XCTest and an inline status JSON string literal, so no resource setup is needed.

Phase 2, store. Check: `swift build` and `swift test` pass.

- `Sources/TailmixUI/TailmixStore.swift`: Modify. Add the init closures and `apply(preview:backup:)`.
- `Tests/TailmixUITests/ImportApplyTests.swift`: Create. `@MainActor` XCTest cases with a fake `readStatus` and a fake `write` that records each argument array and fails on a chosen call.

Phase 3, user interface. Check: `scripts/bundle.sh`, then the manual checks below.

- `Sources/TailmixUI/SettingsView.swift`: Modify. Add `case backup = "Backup"` with icon `externaldrive` to `Pane`, a `BackupPane`, and an `ImportSheet`.

Phase 4, documentation.

- `README.md`: Modify. Add one feature line and a short "Back up rules" section: what the file holds, and that import merges.

## Tests

Unit tests in `RulesBackupTests.swift`:

- Export keeps only `bound` IP and DNS bindings, holds no IDs or state, omits nil flags, and writes nil collections as empty arrays.
- Export, encode, decode, and plan against the same status gives an empty plan.
- A binding held by a different profile gives `bindRoute(from:)`, and its `commands` are exactly the unbind array, then the bind array.
- A file DNS domain that is only an automatic route gives `bindDNS(from: nil)`.
- Bindings in the current status that are not in the file give no change.
- Both flag kinds change when they differ. An omitted flag gives no change.
- An unknown profile gives one `SkippedRule` per rule.
- Only missing search domains give `addSearchDomain`.
- `decode` throws the exact message for: a wrong `format`, `version: 0`, `version: 2`, a missing required field, and a duplicate prefix.

Store tests in `ImportApplyTests.swift`:

- A failing `readStatus` returns `.statusFailed` and records zero writes.
- A fresh status that gives a different plan returns `.changed` with the new plan and records zero writes.
- A move whose bind fails after the unbind succeeds: the recorded writes are the unbind and the bind only, later changes do not run, and the result is `applied` equal to the changes before the move, with the bind error.
- A second `apply` while the first awaits returns `.busy` and records no extra writes.
- `isBusy` is false after each of these outcomes.

Manual checks in the bundled app:

- Export while locked, then import the same file: the sheet says all rules are already set.
- Unbind one route, import: the preview lists one bind, and Apply restores it.
- Apply is disabled while locked and enabled after unlock in the sheet.
- Cancel applies nothing.
- A double click on Apply runs the commands once.
- A file with a rule for a missing profile shows it as skipped.
