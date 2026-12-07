import XCTest

@testable import TailmixUI

let statusJSON = """
  {
    "state": "up",
    "profiles": [
      { "id": "p_1", "name": "home", "kind": "tailscale", "enabled": true, "acceptAllRoutes": true, "acceptAllDnsRoutes": false },
      { "id": "p_2", "name": "work", "kind": "tailscale", "enabled": true, "acceptAllRoutes": false }
    ],
    "ipRoutes": {
      "bindings": [
        { "prefix": "10.0.0.0/8", "profileName": "work", "policy": "bound", "state": "installed" },
        { "prefix": "192.168.1.0/24", "profileName": "home", "policy": "accepted" }
      ]
    },
    "dnsRoutes": {
      "automatic": [{ "domain": "home.ts.net", "profileName": "home", "policy": "automatic", "source": "magicdns" }],
      "bindings": [{ "domain": "corp.example.com", "profileName": "work", "policy": "bound" }]
    },
    "searchDomains": { "desired": ["corp.example.com"] }
  }
  """

func makeStatus(_ json: String = statusJSON) throws -> TailmixStatus {
  try JSONDecoder().decode(TailmixStatus.self, from: Data(json.utf8))
}

func makeBackup(
  profiles: [RulesBackup.ProfileRules] = [],
  ipBindings: [RulesBackup.IPBinding] = [],
  dnsBindings: [RulesBackup.DNSBinding] = [],
  searchDomains: [String] = []
) -> RulesBackup {
  RulesBackup(
    exportedAt: Date(timeIntervalSince1970: 1_800_000_000),
    tailmixVersion: nil,
    profiles: profiles,
    ipBindings: ipBindings,
    dnsBindings: dnsBindings,
    searchDomains: searchDomains
  )
}

final class RulesBackupTests: XCTestCase {
  func testExportKeepsOnlyBoundRules() throws {
    let backup = RulesBackup(status: try makeStatus(), tailmixVersion: "0.1.24", now: .now)

    XCTAssertEqual(backup.ipBindings, [.init(prefix: "10.0.0.0/8", profile: "work")])
    XCTAssertEqual(backup.dnsBindings, [.init(domain: "corp.example.com", profile: "work")])
    XCTAssertEqual(backup.searchDomains, ["corp.example.com"])
    XCTAssertEqual(
      backup.profiles,
      [
        .init(name: "home", acceptAllRoutes: true, acceptAllDnsRoutes: false),
        .init(name: "work", acceptAllRoutes: false, acceptAllDnsRoutes: nil),
      ]
    )
  }

  func testExportFileHoldsNoIDsOrStateAndOmitsNilFlags() throws {
    let data = try RulesBackup(status: try makeStatus(), tailmixVersion: nil, now: .now).encoded()
    let text = String(decoding: data, as: UTF8.self)
    let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let profiles = try XCTUnwrap(json["profiles"] as? [[String: Any]])

    XCTAssertFalse(text.contains("p_1"))
    XCTAssertFalse(text.contains("installed"))
    XCTAssertNil(json["tailmixVersion"])
    XCTAssertEqual(Set(profiles[1].keys), ["name", "acceptAllRoutes"])
  }

  func testExportWritesNilCollectionsAsEmptyArrays() throws {
    let backup = RulesBackup(status: try makeStatus(#"{ "state": "down", "profiles": [] }"#), tailmixVersion: nil, now: .now)

    XCTAssertEqual(backup.ipBindings, [])
    XCTAssertEqual(backup.dnsBindings, [])
    XCTAssertEqual(backup.searchDomains, [])
  }

  func testRoundTripGivesEmptyPlan() throws {
    let status = try makeStatus()
    let decoded = try RulesBackup.decode(RulesBackup(status: status, tailmixVersion: "0.1.24", now: .now).encoded())
    let plan = ImportPlan(backup: decoded, status: status)

    XCTAssertEqual(plan.changes, [])
    XCTAssertEqual(plan.skipped, [])
  }

  func testBindingHeldByOtherProfileIsMoved() throws {
    let plan = ImportPlan(backup: makeBackup(ipBindings: [.init(prefix: "10.0.0.0/8", profile: "home")]), status: try makeStatus())

    XCTAssertEqual(plan.changes, [.bindRoute(profile: "home", prefix: "10.0.0.0/8", from: "work")])
    XCTAssertEqual(
      plan.changes[0].commands,
      [
        ["routes", "unbind", "10.0.0.0/8", "--profile", "work"],
        ["routes", "bind", "--profile", "home", "10.0.0.0/8"],
      ]
    )
  }

  func testNonBoundRouteIsBound() throws {
    let plan = ImportPlan(backup: makeBackup(ipBindings: [.init(prefix: "192.168.1.0/24", profile: "home")]), status: try makeStatus())

    XCTAssertEqual(plan.changes, [.bindRoute(profile: "home", prefix: "192.168.1.0/24", from: nil)])
    XCTAssertEqual(plan.changes[0].commands, [["routes", "bind", "--profile", "home", "192.168.1.0/24"]])
  }

  func testAutomaticDNSRouteIsBound() throws {
    let plan = ImportPlan(backup: makeBackup(dnsBindings: [.init(domain: "home.ts.net", profile: "home")]), status: try makeStatus())

    XCTAssertEqual(plan.changes, [.bindDNS(profile: "home", domain: "home.ts.net", from: nil)])
    XCTAssertEqual(plan.changes[0].commands, [["dns", "routes", "bind", "--profile", "home", "home.ts.net"]])
  }

  func testRulesNotInFileStay() throws {
    XCTAssertEqual(ImportPlan(backup: makeBackup(), status: try makeStatus()).changes, [])
  }

  func testFlagsChangeOnlyWhenSetAndDifferent() throws {
    let backup = makeBackup(profiles: [
      .init(name: "home", acceptAllRoutes: false, acceptAllDnsRoutes: true),
      .init(name: "work", acceptAllRoutes: nil, acceptAllDnsRoutes: nil),
    ])
    let plan = ImportPlan(backup: backup, status: try makeStatus())

    XCTAssertEqual(plan.changes, [.acceptAllRoutes(profile: "home", isOn: false), .acceptAllDNS(profile: "home", isOn: true)])
    XCTAssertEqual(
      plan.changes.flatMap(\.commands),
      [
        ["routes", "set", "--profile", "home", "--accept-all=false"],
        ["dns", "routes", "set", "--profile", "home", "--accept-all=true"],
      ]
    )
  }

  func testUnknownProfileIsSkippedPerRule() throws {
    let backup = makeBackup(
      profiles: [.init(name: "ghost", acceptAllRoutes: true, acceptAllDnsRoutes: false)],
      ipBindings: [.init(prefix: "10.9.0.0/16", profile: "ghost")],
      dnsBindings: [.init(domain: "ghost.example.com", profile: "ghost")]
    )
    let plan = ImportPlan(backup: backup, status: try makeStatus())

    XCTAssertEqual(plan.changes, [])
    XCTAssertEqual(plan.skipped.count, 4)
    XCTAssertEqual(plan.skipped[0], SkippedRule(rule: "Accept all routes on ghost: on", reason: "profile ghost does not exist"))
  }

  func testOnlyMissingSearchDomainsAreAdded() throws {
    let plan = ImportPlan(backup: makeBackup(searchDomains: ["corp.example.com", "lab.example.com"]), status: try makeStatus())

    XCTAssertEqual(plan.changes, [.addSearchDomain("lab.example.com")])
    XCTAssertEqual(plan.changes[0].commands, [["dns", "search", "add", "lab.example.com"]])
  }

  func testDecodeErrors() throws {
    let valid = String(decoding: try makeBackup().encoded(), as: UTF8.self)
    let cases: [(String, String)] = [
      (valid.replacingOccurrences(of: "tailmix-ui-rules", with: "other"), "This file is not a Tailmix UI rules file."),
      (valid.replacingOccurrences(of: #""version" : 1"#, with: #""version" : 0"#), "This file is not a Tailmix UI rules file."),
      (valid.replacingOccurrences(of: #""version" : 1"#, with: #""version" : 2"#), "This file needs a newer Tailmix UI."),
      ("not json", "This file is not a Tailmix UI rules file."),
    ]
    for (json, message) in cases {
      XCTAssertThrowsError(try RulesBackup.decode(Data(json.utf8))) { error in
        XCTAssertEqual(error.localizedDescription, message, json)
      }
    }

    let missing = valid.replacingOccurrences(of: #""searchDomains" : ["#, with: #""other" : ["#)
    XCTAssertThrowsError(try RulesBackup.decode(Data(missing.utf8))) { error in
      XCTAssertTrue(error.localizedDescription.hasPrefix("The rules file is damaged: "), error.localizedDescription)
    }

    let duplicate = try makeBackup(ipBindings: [.init(prefix: "10.0.0.0/8", profile: "home"), .init(prefix: "10.0.0.0/8", profile: "work")]).encoded()
    XCTAssertThrowsError(try RulesBackup.decode(duplicate)) { error in
      XCTAssertEqual(error.localizedDescription, "The rules file lists 10.0.0.0/8 twice.")
    }
  }
}
