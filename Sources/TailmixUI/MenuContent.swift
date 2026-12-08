import SwiftUI

struct MenuContent: View {
  let store: TailmixStore
  let updater: AppUpdater
  @Environment(\.openWindow) private var openWindow

  var body: some View {
    let isLocked = store.unlockedUntil == nil
    VStack(alignment: .leading, spacing: 10) {
      Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
        GridRow {
          Text("Tailmix").font(.headline)
            .frame(maxWidth: .infinity, alignment: .leading)
          MenuSwitch(
            title: "Tailmix",
            isOn: Binding(get: { store.status?.isUp ?? false }, set: store.setUp),
            isLocked: isLocked,
            isDisabled: store.status == nil || store.isBusy
          )
        }

        Divider()

        ForEach(store.status?.profiles ?? []) { profile in
          GridRow {
            VStack(alignment: .leading) {
              Text(profile.name)
              Text("\(profile.magicDnsSuffix ?? profile.kind) · \(profile.runtimeState ?? "unknown")")
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            MenuSwitch(
              title: profile.name,
              isOn: Binding(get: { profile.enabled }, set: { store.setEnabled(profile, $0) }),
              isLocked: isLocked,
              isDisabled: store.isBusy
            )
          }
        }
      }

      if let error = store.lastError {
        Text(error).font(.caption).foregroundStyle(.red).lineLimit(3)
      }

      Divider()

      LockBar(store: store)

      Divider()

      HStack {
        Button("Check for Updates…", action: updater.checkForUpdates)
          .disabled(!updater.canCheckForUpdates)
        Spacer()
        Button("Privacy Policy") { NSWorkspace.shared.open(Telemetry.privacyPolicyURL) }
      }

      HStack {
        Button("Settings…") {
          NSApp.activate()
          openWindow(id: "settings")
        }
        Spacer()
        Button("Quit") {
          Task {
            await store.lock()
            NSApp.terminate(nil)
          }
        }
      }
    }
    .padding(12)
    .frame(width: 300)
  }
}

/// Disabled while locked, with the not-allowed cursor: a locked click would only open the password prompt.
private struct MenuSwitch: View {
  let title: String
  let isOn: Binding<Bool>
  let isLocked: Bool
  let isDisabled: Bool

  var body: some View {
    Toggle(title, isOn: isOn)
      .labelsHidden()
      .toggleStyle(.switch)
      .disabled(isLocked || isDisabled)
      // Outside `.disabled`, so hover still fires on a disabled switch.
      .onContinuousHover { phase in
        switch phase {
        case .active where isLocked:
          NSCursor.operationNotAllowed.set()
        case .active, .ended:
          NSCursor.arrow.set()
        }
      }
      .gridColumnAlignment(.trailing)
  }
}
