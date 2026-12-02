import Foundation

// Shapes mirror `tailmix status --json` (v0.1.22). Unknown fields are ignored.

struct TailmixStatus: Decodable {
  let state: String
  let profiles: [Profile]
  let ipRoutes: IPRoutes?
  let dnsRoutes: DNSRoutes?
  let searchDomains: SearchDomains?

  var isUp: Bool { state == "up" }
}

struct Profile: Decodable, Identifiable, Hashable {
  let id: String
  let name: String
  let kind: String
  let enabled: Bool
  let acceptAllRoutes: Bool?
  let acceptAllDnsRoutes: Bool?
  let runtimeState: String?
  let backendState: String?
  let magicDnsSuffix: String?
  let selfDnsName: String?
  let selfIps: [String]?
  let peerCount: Int?
  let shieldsUp: Bool?

  var isRunning: Bool { runtimeState == "running" }
}

struct IPRoutes: Decodable {
  let acceptAllProfiles: [AcceptAllProfile]?
  let bindings: [RouteBinding]?
}

struct AcceptAllProfile: Decodable, Hashable {
  let profileName: String
  let state: String
}

struct RouteBinding: Decodable, Identifiable, Hashable {
  let prefix: String
  let profileName: String
  let policy: String?
  let state: String?
  let primaryRouter: String?

  var id: String { "\(profileName)|\(prefix)" }
}

struct DNSRoutes: Decodable {
  let automatic: [DNSRoute]?
  let bindings: [DNSRoute]?

  var all: [DNSRoute] { (bindings ?? []) + (automatic ?? []) }
}

struct DNSRoute: Decodable, Identifiable, Hashable {
  let domain: String
  let profileName: String
  let policy: String?
  let source: String?
  let state: String?

  var id: String { "\(profileName)|\(domain)" }
}

struct SearchDomains: Decodable {
  let desired: [String]?
}

struct UpdateStatus: Decodable {
  let enabled: Bool
  let currentVersion: String
  let state: String
  let availableVersion: String?
  let lastChecked: Date?
}
