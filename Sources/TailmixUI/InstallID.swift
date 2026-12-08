import Foundation

/// Random ID sent with crash reports, so a user can quote it to ask for deletion. Kept after opt-out for that reason.
enum InstallID {
  static let key = "telemetryInstallID"

  /// Creates and stores a new UUID on the first call.
  static func current(in defaults: UserDefaults) -> String {
    if let id = defaults.string(forKey: key) {
      return id
    }
    let id = UUID().uuidString
    defaults.set(id, forKey: key)
    return id
  }
}
