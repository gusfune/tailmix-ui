import SwiftUI

struct MenuContent: View {
  let store: TailmixStore
  @Environment(\.openWindow) private var openWindow

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Toggle(isOn: Binding(get: { store.status?.isUp ?? false }, set: store.setUp)) {
        Text("Tailmix").font(.headline)
      }
      .toggleStyle(.switch)
      .disabled(store.status == nil || store.isBusy)

      Divider()

      ForEach(store.status?.profiles ?? []) { profile in
        Toggle(isOn: Binding(get: { profile.enabled }, set: { store.setEnabled(profile, $0) })) {
          VStack(alignment: .leading) {
            Text(profile.name)
            Text("\(profile.magicDnsSuffix ?? profile.kind) · \(profile.runtimeState ?? "unknown")")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }
        .toggleStyle(.switch)
        .disabled(store.isBusy)
      }

      if let error = store.lastError {
        Text(error).font(.caption).foregroundStyle(.red).lineLimit(3)
      }

      Divider()

      LockBar(store: store)

      Divider()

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
