import XCTest

@MainActor
final class PrivacyPolicyTests: XCTestCase {
  private let app = XCUIApplication()
  private var screens: LaunchScreens { LaunchScreens(app: app) }
  private var row: XCUIElement { app.buttons["privacyPolicyRow"] }
  private var terms: XCUIElement { screens.any("spaceflightTerms") }
  private var shelf: XCUIElement { screens.any("topShelfStyle") }
  private var text: XCUIElement { screens.any("privacyPolicyText") }

  override func setUp() async throws {
    continueAfterFailure = false
  }

  func testThePolicyOpensAndBackReturnsToTheRow() async throws {
    try await screens.openSettings(arguments: ["-AATReset", "YES"])
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(screens.eventually(upTo: 5) { terms.hasFocus }, "Down did not reach the second switch")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(screens.eventually(upTo: 5) { shelf.hasFocus }, "Down did not reach the Top Shelf row")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(screens.eventually(upTo: 5) { row.hasFocus }, "Down did not reach the row")

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(text.appears(within: 10), "the policy did not open")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(screens.eventually(upTo: 5) { !text.exists }, "Back left the text on screen")
    XCTAssertTrue(screens.eventually(upTo: 5) { row.hasFocus }, "Back did not return to the row")
  }
}
