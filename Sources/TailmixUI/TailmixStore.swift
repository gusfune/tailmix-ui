import Foundation
import Observation

@MainActor
@Observable
final class TailmixStore {
  private(set) var status: TailmixStatus?
  private(set) var update: UpdateStatus?
  private(set) var lastError: String?
  private(set) var isBusy = false
  private(set) var unlockedUntil: Date?

  static let unlockMinutes = 5

  private var pollTask: Task<Void, Never>?
  private let readStatus: @Sendable () async throws -> TailmixStatus
  private let write: @Sendable ([String]) async throws -> Void

  /// Only `apply` uses the closures, so tests can fake the CLI.
  init(
    readStatus: @escaping @Sendable () async throws -> TailmixStatus = { try await TailmixCLI.read(TailmixStatus.self, "status") },
    write: @escaping @Sendable ([String]) async throws -> Void = TailmixCLI.write
  ) {
    self.readStatus = readStatus
    self.write = write
  }

  func startPolling(every seconds: Double = 5) {
    guard pollTask == nil else {
      return
    }
    pollTask = Task {
      // Clears a rule left behind when a reboot killed its expiry timer.
      await TailmixCLI.lock()
      while !Task.isCancelled {
        await refresh()
        try? await Task.sleep(for: .seconds(seconds))
      }
    }
  }

  func refresh() async {
    if let until = unlockedUntil, until <= .now {
      unlockedUntil = nil
    }
    do {
      status = try await TailmixCLI.read(TailmixStatus.self, "status")
      update = try await TailmixCLI.read(UpdateStatus.self, "update", "status")
      lastError = nil
    } catch {
      lastError = error.localizedDescription
    }
  }

  func setUp(_ isUp: Bool) { perform(isUp ? ["up"] : ["down"]) }

  func setEnabled(_ profile: Profile, _ isEnabled: Bool) {
    perform(["profiles", isEnabled ? "enable" : "disable", profile.name])
  }

  func restart(_ profile: Profile) { perform(["profiles", "restart", profile.name]) }

  func setAcceptAllRoutes(_ profile: Profile, _ isOn: Bool) {
    perform(TailmixCommand.setAcceptAllRoutes(profile: profile.name, isOn: isOn))
  }

  func setAcceptAllDNS(_ profile: Profile, _ isOn: Bool) {
    perform(TailmixCommand.setAcceptAllDNS(profile: profile.name, isOn: isOn))
  }

  func bindRoute(profile: String, prefix: String) {
    perform(TailmixCommand.bindRoute(profile: profile, prefix: prefix))
  }

  func unbindRoute(_ binding: RouteBinding) { perform(TailmixCommand.unbindRoute(binding.prefix)) }

  func bindDNS(profile: String, domain: String) {
    perform(TailmixCommand.bindDNS(profile: profile, domain: domain))
  }

  func unbindDNS(_ route: DNSRoute) { perform(TailmixCommand.unbindDNS(route.domain)) }

  func setAutoUpdate(_ isOn: Bool) { perform(["update", isOn ? "enable" : "disable"]) }

  func checkForUpdate() { perform(["update", "check"]) }

  func applyUpdate() { perform(["update", "apply"]) }

  /// Checks the preview against a fresh status, then runs each change in order and stops at the first error.
  func apply(preview: ImportPlan, backup: RulesBackup) async -> ImportOutcome {
    // MainActor: the check and the set run before the first await, so a double click runs once.
    guard !isBusy else {
      return .busy
    }
    isBusy = true
    defer { isBusy = false }

    let fresh: TailmixStatus
    do {
      fresh = try await readStatus()
    } catch {
      return .statusFailed(error.localizedDescription)
    }
    status = fresh
    let plan = ImportPlan(backup: backup, status: fresh)
    guard plan == preview else {
      return .changed(plan)
    }

    var applied = 0
    var failure: String?
    changes: for change in plan.changes {
      for command in change.commands {
        do {
          try await write(command)
        } catch {
          failure = error.localizedDescription
          break changes
        }
      }
      applied += 1
    }
    if let next = try? await readStatus() {
      status = next
    }
    return .done(ImportResult(applied: applied, total: plan.changes.count, error: failure))
  }

  func unlock() {
    isBusy = true
    Task {
      defer { isBusy = false }
      do {
        try await TailmixCLI.unlock(minutes: Self.unlockMinutes)
        unlockedUntil = .now.addingTimeInterval(Double(Self.unlockMinutes * 60))
        lastError = nil
      } catch {
        lastError = error.localizedDescription
      }
    }
  }

  func lock() async {
    await TailmixCLI.lock()
    unlockedUntil = nil
  }

  /// A change while locked opens the unlock prompt and is not applied.
  private func perform(_ args: [String]) {
    guard unlockedUntil != nil else {
      unlock()
      return
    }
    isBusy = true
    Task {
      defer { isBusy = false }
      do {
        try await TailmixCLI.write(args)
        await refresh()
      } catch {
        lastError = error.localizedDescription
      }
    }
  }
}
