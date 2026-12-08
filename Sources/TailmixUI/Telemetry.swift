import AppKit
import Sentry

/// Anonymous crash and performance reports to Sentry. Off until the user opts in.
@MainActor
enum Telemetry {
  static let enabledKey = "telemetryEnabled"

  // A Sentry DSN only allows sending events, so it is safe to ship in the binary.
  private static let dsn = "https://c180791ef3ad956cd926a0a79dc8c111@o4512565796536320.ingest.de.sentry.io/4512565813510224"

  /// Asks once, on the first launch, then starts or stops the SDK to match the stored choice.
  static func start() {
    if UserDefaults.standard.object(forKey: enabledKey) == nil {
      UserDefaults.standard.set(askConsent(), forKey: enabledKey)
    }
    apply()
  }

  static func apply() {
    if UserDefaults.standard.bool(forKey: enabledKey) {
      startSDK()
    } else if SentrySDK.isEnabled {
      SentrySDK.close()
    }
  }

  private static func askConsent() -> Bool {
    NSApp.activate()
    let alert = NSAlert()
    alert.messageText = "Help improve Tailmix UI"
    alert.informativeText = """
      Tailmix UI can send anonymous crash reports and performance data. \
      The reports hold the app version, the macOS version, and the Mac model. \
      They do not hold your name, IP address, profiles, routes, or domains.

      You can change this later in Settings > Privacy.
      """
    alert.addButton(withTitle: "Share Reports")
    alert.addButton(withTitle: "Don't Share")
    return alert.runModal() == .alertFirstButtonReturn
  }

  private static func startSDK() {
    guard !SentrySDK.isEnabled else {
      return
    }
    SentrySDK.start { options in
      options.dsn = dsn
      #if DEBUG
        options.debug = true
      #endif
      options.sendDefaultPii = false
      options.tracesSampleRate = 0.2
      options.beforeSend = { event in
        // The host name often holds the owner's name, for example "Gus's MacBook Pro".
        event.serverName = nil
        return event
      }
    }
  }
}
