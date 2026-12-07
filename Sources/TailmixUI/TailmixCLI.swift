import AppKit

struct TailmixError: LocalizedError {
  let message: String
  var errorDescription: String? { message }
}

/// Argument arrays for tailmix changes, shared by the store and the rules import.
enum TailmixCommand {
  static func setAcceptAllRoutes(profile: String, isOn: Bool) -> [String] {
    ["routes", "set", "--profile", profile, "--accept-all=\(isOn)"]
  }

  static func setAcceptAllDNS(profile: String, isOn: Bool) -> [String] {
    ["dns", "routes", "set", "--profile", profile, "--accept-all=\(isOn)"]
  }

  static func bindRoute(profile: String, prefix: String) -> [String] {
    ["routes", "bind", "--profile", profile, prefix]
  }

  /// With `profile`, tailmix refuses the unbind when another profile holds the prefix.
  static func unbindRoute(_ prefix: String, profile: String? = nil) -> [String] {
    ["routes", "unbind", prefix] + (profile.map { ["--profile", $0] } ?? [])
  }

  static func bindDNS(profile: String, domain: String) -> [String] {
    ["dns", "routes", "bind", "--profile", profile, domain]
  }

  static func unbindDNS(_ domain: String, profile: String? = nil) -> [String] {
    ["dns", "routes", "unbind", domain] + (profile.map { ["--profile", $0] } ?? [])
  }

  static func addSearchDomain(_ domain: String) -> [String] {
    ["dns", "search", "add", domain]
  }
}

/// Runs the `tailmix` CLI. Reads run as the user; writes need root (the daemon rejects them otherwise).
enum TailmixCLI {
  static let binary = "/usr/local/bin/tailmix"

  static func read<T: Decodable>(_ type: T.Type, _ args: String...) async throws -> T {
    let output = try await run(binary, args + ["--json"])
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try decoder.decode(T.self, from: output)
  }

  private static let sudoersFile = "/etc/sudoers.d/tailmix-ui"
  private static let lockCommand = ["/bin/rm", "-f", sudoersFile]

  /// Needs the sudoers rule from `unlock`; without it `sudo -n` fails.
  static func write(_ args: [String]) async throws {
    _ = try await run("/usr/bin/sudo", ["-n", binary] + args)
  }

  /// Installs a sudoers rule for the app's tailmix commands; a root timer deletes it after `minutes`.
  static func unlock(minutes: Int) async throws {
    let commands = ["up", "down", "profiles *", "routes *", "dns *", "update *"].map { "\(binary) \($0)" }
    let rule = "\(NSUserName()) ALL=(root) NOPASSWD: " + (commands + [lockCommand.joined(separator: " ")]).joined(separator: ", ")
    // visudo validates first: a broken file in sudoers.d breaks sudo for the whole system.
    let script = [
      "set -e",
      "tmp=$(/usr/bin/mktemp)",
      "trap '/bin/rm -f \"$tmp\"' EXIT",
      "printf '%s\\n' \"$2\" > \"$tmp\"",
      "/usr/sbin/visudo -cqf \"$tmp\"",
      "/usr/bin/install -m 0440 -o root -g wheel \"$tmp\" \(sudoersFile)",
      "/usr/bin/nohup /bin/sh -c \"/bin/sleep $1; /bin/rm -f \(sudoersFile)\" >/dev/null 2>&1 &",
    ].joined(separator: "; ")
    try await runAsAdmin(["/bin/sh", "-c", script, "tailmix-ui", String(minutes * 60), rule].map(shellQuote).joined(separator: " "))
    do {
      _ = try await run("/usr/bin/sudo", ["-n", "-l", binary, "up"])
    } catch {
      throw TailmixError(message: "Rule installed, but sudo ignores it. Check that /etc/sudoers includes /private/etc/sudoers.d.")
    }
  }

  /// Deletes the sudoers rule. Without a rule, `sudo -n` fails and there is nothing to delete.
  static func lock() async {
    _ = try? await run("/usr/bin/sudo", ["-n"] + lockCommand)
  }

  /// Runs in-process: an `osascript` child cannot show the password dialog (error -60007).
  @MainActor
  private static func runAsAdmin(_ command: String) throws {
    let escaped = command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    var errorInfo: NSDictionary?
    NSAppleScript(source: "do shell script \"\(escaped)\" with administrator privileges")?.executeAndReturnError(&errorInfo)
    // The password dialog hands focus to the previous app, which hides the settings window behind it.
    NSApp.activate()
    if let errorInfo {
      throw TailmixError(message: errorInfo[NSAppleScript.errorMessage] as? String ?? "\(errorInfo)")
    }
  }

  private static func shellQuote(_ value: String) -> String {
    "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
  }

  private static func run(_ executable: String, _ args: [String]) async throws -> Data {
    try await Task.detached {
      let process = Process()
      let stdout = Pipe()
      let stderr = Pipe()
      process.executableURL = URL(fileURLWithPath: executable)
      process.arguments = args
      process.standardOutput = stdout
      process.standardError = stderr
      try process.run()
      // Drain stdout before waiting, or a full pipe buffer blocks the child forever.
      let out = stdout.fileHandleForReading.readDataToEndOfFile()
      let err = stderr.fileHandleForReading.readDataToEndOfFile()
      process.waitUntilExit()
      if process.terminationStatus == 0 {
        return out
      }
      let text = String(decoding: err.isEmpty ? out : err, as: UTF8.self)
        .trimmingCharacters(in: .whitespacesAndNewlines)
      throw TailmixError(message: text.isEmpty ? "exit \(process.terminationStatus)" : text)
    }.value
  }
}
