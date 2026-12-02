import SwiftUI

/// Padlock footer in the style of the classic System Settings lock.
struct LockBar: View {
  let store: TailmixStore

  var body: some View {
    let isUnlocked = store.unlockedUntil != nil
    Button {
      if isUnlocked {
        Task { await store.lock() }
      } else {
        store.unlock()
      }
    } label: {
      HStack(spacing: 8) {
        Image(systemName: isUnlocked ? "lock.open" : "lock")
          .font(.title2)
          .frame(width: 24)
        Text(isUnlocked ? "Click the lock to prevent further changes." : "Click the lock to make changes.")
          .font(.callout)
          .foregroundStyle(.secondary)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(store.isBusy)
    .accessibilityLabel(isUnlocked ? "Lock changes" : "Unlock changes")
  }
}
