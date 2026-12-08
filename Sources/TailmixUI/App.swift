import AppKit
import SwiftUI

@main
struct TailmixUIApp: App {
  @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
  @State private var store: TailmixStore
  @State private var updater: AppUpdater

  init() {
    // Menu bar only: no Dock icon, still able to open windows.
    NSApplication.shared.setActivationPolicy(.accessory)
    let store = TailmixStore()
    _store = State(initialValue: store)
    _updater = State(initialValue: AppUpdater(lock: { await store.lock() }))
  }

  var body: some Scene {
    MenuBarExtra {
      MenuContent(store: store, updater: updater)
        .task { store.startPolling() }
    } label: {
      Image(systemName: store.status?.isUp == true ? "network" : "network.slash")
    }
    .menuBarExtraStyle(.window)

    Window("Tailmix", id: "settings") {
      SettingsView(store: store, updater: updater)
        .frame(minWidth: 720, minHeight: 460)
        .task { store.startPolling() }
    }
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    Telemetry.start()
  }
}
