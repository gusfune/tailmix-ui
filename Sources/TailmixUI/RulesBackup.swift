import Foundation

/// The rules file. Rules are keyed by profile name, because profile IDs differ between hosts.
struct RulesBackup: Codable, Equatable {
  struct ProfileRules: Codable, Equatable {
    let name: String
    let acceptAllRoutes: Bool?
    let acceptAllDnsRoutes: Bool?
  }

  struct IPBinding: Codable, Equatable {
    let prefix: String
    let profile: String
  }

  struct DNSBinding: Codable, Equatable {
    let domain: String
    let profile: String
  }

  static let formatName = "tailmix-ui-rules"
  static let currentVersion = 1

  var format = formatName
  var version = currentVersion
  let exportedAt: Date
  let tailmixVersion: String?
  let profiles: [ProfileRules]
  let ipBindings: [IPBinding]
  let dnsBindings: [DNSBinding]
  let searchDomains: [String]

  func encoded() throws -> Data {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    return try encoder.encode(self)
  }

  /// Throws `TailmixError` with a message for the user. A file that throws applies nothing.
  static func decode(_ data: Data) throws -> RulesBackup {
    struct Header: Decodable {
      let format: String
      let version: Int
    }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    guard let header = try? decoder.decode(Header.self, from: data), header.format == formatName, header.version >= 1 else {
      throw TailmixError(message: "This file is not a Tailmix UI rules file.")
    }
    guard header.version <= currentVersion else {
      throw TailmixError(message: "This file needs a newer Tailmix UI.")
    }
    let backup: RulesBackup
    do {
      backup = try decoder.decode(RulesBackup.self, from: data)
    } catch {
      throw TailmixError(message: "The rules file is damaged: \(error.localizedDescription)")
    }
    let keyLists = [
      backup.profiles.map(\.name),
      backup.ipBindings.map(\.prefix),
      backup.dnsBindings.map(\.domain),
      backup.searchDomains,
    ]
    for keys in keyLists {
      var seen = Set<String>()
      for key in keys where !seen.insert(key).inserted {
        throw TailmixError(message: "The rules file lists \(key) twice.")
      }
    }
    return backup
  }
}

// In an extension, so the memberwise init stays available.
extension RulesBackup {
  init(status: TailmixStatus, tailmixVersion: String?, now: Date) {
    self.init(
      exportedAt: now,
      tailmixVersion: tailmixVersion,
      profiles: status.profiles.map {
        ProfileRules(name: $0.name, acceptAllRoutes: $0.acceptAllRoutes, acceptAllDnsRoutes: $0.acceptAllDnsRoutes)
      },
      ipBindings: (status.ipRoutes?.bindings ?? []).filter { $0.policy == "bound" }.map {
        IPBinding(prefix: $0.prefix, profile: $0.profileName)
      },
      dnsBindings: (status.dnsRoutes?.bindings ?? []).filter { $0.policy == "bound" }.map {
        DNSBinding(domain: $0.domain, profile: $0.profileName)
      },
      searchDomains: status.searchDomains?.desired ?? []
    )
  }
}

enum ImportChange: Equatable, Hashable {
  case acceptAllRoutes(profile: String, isOn: Bool)
  case acceptAllDNS(profile: String, isOn: Bool)
  /// `from` is the profile that holds the binding now.
  case bindRoute(profile: String, prefix: String, from: String?)
  case bindDNS(profile: String, domain: String, from: String?)
  case addSearchDomain(String)

  /// A move is an unbind, then a bind.
  var commands: [[String]] {
    switch self {
    case let .acceptAllRoutes(profile, isOn):
      [TailmixCommand.setAcceptAllRoutes(profile: profile, isOn: isOn)]
    case let .acceptAllDNS(profile, isOn):
      [TailmixCommand.setAcceptAllDNS(profile: profile, isOn: isOn)]
    case let .bindRoute(profile, prefix, from):
      (from.map { [TailmixCommand.unbindRoute(prefix, profile: $0)] } ?? [])
        + [TailmixCommand.bindRoute(profile: profile, prefix: prefix)]
    case let .bindDNS(profile, domain, from):
      (from.map { [TailmixCommand.unbindDNS(domain, profile: $0)] } ?? [])
        + [TailmixCommand.bindDNS(profile: profile, domain: domain)]
    case let .addSearchDomain(domain):
      [TailmixCommand.addSearchDomain(domain)]
    }
  }

  var label: String {
    switch self {
    case let .acceptAllRoutes(profile, isOn):
      "Accept all routes on \(profile): \(isOn ? "on" : "off")"
    case let .acceptAllDNS(profile, isOn):
      "Accept all DNS routes on \(profile): \(isOn ? "on" : "off")"
    case let .bindRoute(profile, prefix, from):
      "Bind \(prefix) to \(profile)" + (from.map { " (moves from \($0))" } ?? "")
    case let .bindDNS(profile, domain, from):
      "Bind \(domain) to \(profile)" + (from.map { " (moves from \($0))" } ?? "")
    case let .addSearchDomain(domain):
      "Add search domain \(domain)"
    }
  }
}

struct SkippedRule: Equatable, Hashable {
  let rule: String
  let reason: String
}

/// The changes that make this Mac match the file. Import merges: rules not in the file stay.
struct ImportPlan: Equatable {
  let changes: [ImportChange]
  let skipped: [SkippedRule]

  init(backup: RulesBackup, status: TailmixStatus) {
    let profiles = Dictionary(uniqueKeysWithValues: status.profiles.map { ($0.name, $0) })
    let boundRoutes = Dictionary(
      (status.ipRoutes?.bindings ?? []).filter { $0.policy == "bound" }.map { ($0.prefix, $0.profileName) },
      uniquingKeysWith: { first, _ in first }
    )
    let boundDNS = Dictionary(
      (status.dnsRoutes?.bindings ?? []).filter { $0.policy == "bound" }.map { ($0.domain, $0.profileName) },
      uniquingKeysWith: { first, _ in first }
    )
    let searchDomains = Set(status.searchDomains?.desired ?? [])

    var changes: [ImportChange] = []
    var skipped: [SkippedRule] = []
    func isKnown(_ profile: String, _ rule: String) -> Bool {
      guard profiles[profile] != nil else {
        skipped.append(SkippedRule(rule: rule, reason: "profile \(profile) does not exist"))
        return false
      }
      return true
    }

    for rules in backup.profiles {
      let current = profiles[rules.name]
      if let isOn = rules.acceptAllRoutes {
        let change = ImportChange.acceptAllRoutes(profile: rules.name, isOn: isOn)
        if isKnown(rules.name, change.label), current?.acceptAllRoutes != isOn {
          changes.append(change)
        }
      }
      if let isOn = rules.acceptAllDnsRoutes {
        let change = ImportChange.acceptAllDNS(profile: rules.name, isOn: isOn)
        if isKnown(rules.name, change.label), current?.acceptAllDnsRoutes != isOn {
          changes.append(change)
        }
      }
    }
    for binding in backup.ipBindings {
      let holder = boundRoutes[binding.prefix]
      let change = ImportChange.bindRoute(profile: binding.profile, prefix: binding.prefix, from: holder)
      if isKnown(binding.profile, change.label), holder != binding.profile {
        changes.append(change)
      }
    }
    for binding in backup.dnsBindings {
      let holder = boundDNS[binding.domain]
      let change = ImportChange.bindDNS(profile: binding.profile, domain: binding.domain, from: holder)
      if isKnown(binding.profile, change.label), holder != binding.profile {
        changes.append(change)
      }
    }
    for domain in backup.searchDomains where !searchDomains.contains(domain) {
      changes.append(.addSearchDomain(domain))
    }

    self.changes = changes
    self.skipped = skipped
  }
}

struct ImportResult: Equatable {
  let applied: Int
  let total: Int
  let error: String?
}

enum ImportOutcome: Equatable {
  /// Another import or change runs.
  case busy
  /// The fresh status read failed. Nothing ran.
  case statusFailed(String)
  /// The fresh plan differs from the preview. Nothing ran.
  case changed(ImportPlan)
  case done(ImportResult)
}
