import XCTest

@testable import TailmixUI

private actor WriteRecorder {
  private(set) var calls: [[String]] = []
  private let failingCall: Int?

  init(failingCall: Int? = nil) {
    self.failingCall = failingCall
  }

  func record(_ args: [String]) throws {
    calls.append(args)
    if calls.count == failingCall {
      throw TailmixError(message: "boom")
    }
  }
}

@MainActor
final class ImportApplyTests: XCTestCase {
  private func makeStore(status: String = statusJSON, delay: Duration = .zero, recorder: WriteRecorder) -> TailmixStore {
    TailmixStore(
      readStatus: {
        try await Task.sleep(for: delay)
        return try makeStatus(status)
      },
      write: { try await recorder.record($0) }
    )
  }

  func testFailedStatusReadWritesNothing() async throws {
    let recorder = WriteRecorder()
    let store = TailmixStore(readStatus: { throw TailmixError(message: "daemon down") }, write: { try await recorder.record($0) })
    let backup = makeBackup(searchDomains: ["lab.example.com"])

    let outcome = await store.apply(preview: ImportPlan(backup: backup, status: try makeStatus()), backup: backup)

    XCTAssertEqual(outcome, .statusFailed("daemon down"))
    let calls = await recorder.calls
    XCTAssertEqual(calls, [])
    XCTAssertFalse(store.isBusy)
  }

  func testChangedStatusReturnsNewPlanAndWritesNothing() async throws {
    let recorder = WriteRecorder()
    let moved = statusJSON.replacingOccurrences(of: #""prefix": "10.0.0.0/8", "profileName": "work""#, with: #""prefix": "10.0.0.0/8", "profileName": "home""#)
    let store = makeStore(status: moved, recorder: recorder)
    let backup = makeBackup(ipBindings: [.init(prefix: "10.0.0.0/8", profile: "home")])

    let outcome = await store.apply(preview: ImportPlan(backup: backup, status: try makeStatus()), backup: backup)

    XCTAssertEqual(outcome, .changed(ImportPlan(backup: backup, status: try makeStatus(moved))))
    let calls = await recorder.calls
    XCTAssertEqual(calls, [])
    XCTAssertFalse(store.isBusy)
  }

  func testFailedBindAfterUnbindStopsTheImport() async throws {
    let recorder = WriteRecorder(failingCall: 3)
    let store = makeStore(recorder: recorder)
    let backup = makeBackup(
      profiles: [.init(name: "home", acceptAllRoutes: false, acceptAllDnsRoutes: nil)],
      ipBindings: [.init(prefix: "10.0.0.0/8", profile: "home")],
      searchDomains: ["lab.example.com"]
    )

    let outcome = await store.apply(preview: ImportPlan(backup: backup, status: try makeStatus()), backup: backup)

    XCTAssertEqual(outcome, .done(ImportResult(applied: 1, total: 3, error: "boom")))
    let calls = await recorder.calls
    XCTAssertEqual(
      calls,
      [
        ["routes", "set", "--profile", "home", "--accept-all=false"],
        ["routes", "unbind", "10.0.0.0/8", "--profile", "work"],
        ["routes", "bind", "--profile", "home", "10.0.0.0/8"],
      ]
    )
    XCTAssertFalse(store.isBusy)
  }

  func testSecondApplyWhileBusyRunsNothing() async throws {
    let recorder = WriteRecorder()
    let store = makeStore(delay: .milliseconds(200), recorder: recorder)
    let backup = makeBackup(searchDomains: ["lab.example.com"])
    let preview = ImportPlan(backup: backup, status: try makeStatus())

    let first = Task { await store.apply(preview: preview, backup: backup) }
    await Task.yield()
    let second = await store.apply(preview: preview, backup: backup)

    XCTAssertEqual(second, .busy)
    let firstOutcome = await first.value
    XCTAssertEqual(firstOutcome, .done(ImportResult(applied: 1, total: 1, error: nil)))
    let calls = await recorder.calls
    XCTAssertEqual(calls, [["dns", "search", "add", "lab.example.com"]])
    XCTAssertFalse(store.isBusy)
  }
}
