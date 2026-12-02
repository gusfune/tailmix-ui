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
    perform(["routes", "set", "--profile", profile.name, "--accept-all=\(isOn)"])
  }

  func setAcceptAllDNS(_ profile: Profile, _ isOn: Bool) {
    perform(["dns", "routes", "set", "--profile", profile.name, "--accept-all=\(isOn)"])
  }

  func bindRoute(profile: String, prefix: String) {
    perform(["routes", "bind", "--profile", profile, prefix])
  }

  func unbindRoute(_ binding: RouteBinding) { perform(["routes", "unbind", binding.prefix]) }

  func bindDNS(profile: String, domain: String) {
    perform(["dns", "routes", "bind", "--profile", profile, domain])
  }

  func unbindDNS(_ route: DNSRoute) { perform(["dns", "routes", "unbind", route.domain]) }

  func setAutoUpdate(_ isOn: Bool) { perform(["update", isOn ? "enable" : "disable"]) }

  func checkForUpdate() { perform(["update", "check"]) }

  func applyUpdate() { perform(["update", "apply"]) }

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
