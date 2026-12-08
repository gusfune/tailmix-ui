import AppKit
import Combine
import Observation
import Sparkle

/// Updates the app itself from the GitHub release feed. Inert in a `swift run` build, which has no bundle or feed URL.
@MainActor
@Observable
final class AppUpdater: NSObject {
  private(set) var canCheckForUpdates = false
  var automaticallyChecksForUpdates = false {
    didSet { controller?.updater.automaticallyChecksForUpdates = automaticallyChecksForUpdates }
  }

  @ObservationIgnored private let lock: () async -> Void
  @ObservationIgnored private var controller: SPUStandardUpdaterController?
  @ObservationIgnored private var canCheckSubscription: AnyCancellable?

  init(lock: @escaping () async -> Void) {
    self.lock = lock
    super.init()
    guard Bundle.main.bundleURL.pathExtension == "app",
      Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil
    else {
      return
    }
    let controller = SPUStandardUpdaterController(
      startingUpdater: true, updaterDelegate: self, userDriverDelegate: self)
    self.controller = controller
    automaticallyChecksForUpdates = controller.updater.automaticallyChecksForUpdates
    // KVO on SPUUpdater does not reach SwiftUI by itself.
    canCheckSubscription = controller.updater.publisher(for: \.canCheckForUpdates)
      .receive(on: DispatchQueue.main)
      .sink { [weak self] value in
        MainActor.assumeIsolated { self?.canCheckForUpdates = value }
      }
  }

  func checkForUpdates() {
    // A menu bar app is never frontmost, so the update window would open behind other apps.
    NSApp.activate()
    controller?.updater.checkForUpdates()
  }
}

extension AppUpdater: @preconcurrency SPUUpdaterDelegate {
  /// Locks changes first, so the sudoers rule does not outlive the app, as Quit does.
  func updater(
    _ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
    untilInvokingBlock installHandler: @escaping () -> Void
  ) -> Bool {
    Task {
      await lock()
      installHandler()
    }
    return true
  }
}

extension AppUpdater: @preconcurrency SPUStandardUserDriverDelegate {
  var supportsGentleScheduledUpdateReminders: Bool { true }

  func standardUserDriverWillHandleShowingUpdate(
    _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
  ) {
    NSApp.activate()
  }
}
