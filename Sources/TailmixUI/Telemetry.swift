import AppKit
import Sentry

/// Crash and performance reports to Sentry. Off until the user opts in.
@MainActor
enum Telemetry {
  static let enabledKey = "telemetryEnabled"
  static let privacyPolicyURL = URL(string: "https://github.com/gusfune/tailmix-ui/blob/main/PRIVACY.md")!

  /// Shared by the consent alert and Settings > Privacy, so both describe the same data.
  static let reportContents = """
    Reports hold the app version, the macOS version, the Mac model, performance data, \
    and a random install ID. They do not hold your name, IP address, profiles, routes, or domains.
    """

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
      Tailmix UI can send crash reports and performance data. \(reportContents)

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
      // Sessions carry Sentry's own installation ID, which the user cannot see or quote.
      options.enableAutoSessionTracking = false
      options.beforeSend = { event in
        // The host name often holds the owner's name, for example "Gus's MacBook Pro".
        event.serverName = nil
        return event
      }
    }
    SentrySDK.setUser(User(userId: InstallID.current(in: .standard)))
  }
}
