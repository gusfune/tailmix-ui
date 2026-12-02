import AppKit
import SwiftUI

@main
struct TailmixUIApp: App {
  @State private var store = TailmixStore()

  init() {
    // Menu bar only: no Dock icon, still able to open windows.
    NSApplication.shared.setActivationPolicy(.accessory)
  }

  var body: some Scene {
    MenuBarExtra {
      MenuContent(store: store)
        .task { store.startPolling() }
    } label: {
      Image(systemName: store.status?.isUp == true ? "network" : "network.slash")
    }
    .menuBarExtraStyle(.window)

    Window("Tailmix", id: "settings") {
      SettingsView(store: store)
        .frame(minWidth: 720, minHeight: 460)
        .task { store.startPolling() }
    }
  }
}
