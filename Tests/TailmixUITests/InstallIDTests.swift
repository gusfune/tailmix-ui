import XCTest

@testable import TailmixUI

final class InstallIDTests: XCTestCase {
  private var suiteName = ""
  private var defaults: UserDefaults!

  override func setUp() {
    suiteName = "InstallIDTests-\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suiteName)
  }

  override func tearDown() {
    defaults.removePersistentDomain(forName: suiteName)
  }

  func testFirstCallMakesUUID() {
    XCTAssertNotNil(UUID(uuidString: InstallID.current(in: defaults)))
  }

  func testSecondCallReturnsSameID() {
    XCTAssertEqual(InstallID.current(in: defaults), InstallID.current(in: defaults))
  }

  func testIDSurvivesRestart() throws {
    let id = InstallID.current(in: defaults)
    let afterRestart = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    XCTAssertEqual(InstallID.current(in: afterRestart), id)
  }
}
