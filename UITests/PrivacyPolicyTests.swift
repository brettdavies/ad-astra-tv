import XCTest

@MainActor
final class PrivacyPolicyTests: XCTestCase {
  private let app = XCUIApplication()
  private var screens: LaunchScreens { LaunchScreens(app: app) }
  private var row: XCUIElement { app.buttons["privacyPolicyRow"] }
  private var help: XCUIElement { app.buttons["helpRow"] }
  private var glossary: XCUIElement { app.buttons["glossaryRow"] }
  private var credits: XCUIElement { app.buttons["photoCreditsRow"] }
  private var shelf: XCUIElement { screens.any("topShelfStyle") }
  private var text: XCUIElement { screens.any("privacyPolicyText") }

  override func setUp() async throws {
    continueAfterFailure = false
  }

  /// The offset is the first number of the debug probe.
  private func scroll() -> Double? {
    let value = screens.any("privacyPolicyScroll").value as? String
    return value?.split(separator: " ").first.flatMap { Double($0) }
  }

  private func offset() -> Double { scroll() ?? 0 }

  private func openThePolicy() async throws {
    try await screens.openSettings()
    _ = screens.eventually(upTo: 1) { false }
    let rows = [
      ("Top Shelf", shelf), ("Help", help), ("Glossary", glossary), ("Photo Credits", credits), ("Privacy Policy", row),
    ]
    for (name, element) in rows {
      XCUIRemote.shared.press(.down)
      XCTAssertTrue(screens.eventually(upTo: 5) { element.hasFocus }, "Down did not reach \(name)")
    }
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(text.appears(within: 10), "the policy did not open")
    XCTAssertTrue(screens.eventually(upTo: 5) { scroll() != nil }, "the scroll probe has no reading")
    _ = screens.eventually(upTo: 1) { false }
  }

  func testBackFromWatchLiveReturnsToThePageAtThePlaceThatWasBeingRead() async throws {
    try await openThePolicy()
    XCUIRemote.shared.press(.down)
    _ = screens.eventually(upTo: 2) { false }
    let place = offset()
    XCTAssertGreaterThan(place, 0, "Down did not move the text")

    try await DevServer.control(["golive": "sample-3"])
    XCTAssertTrue(screens.watchLive.appears(within: 30), "the notice did not show")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(screens.eventually(upTo: 5) { screens.watchLive.hasFocus }, "Right did not reach Watch Live")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(screens.eventually(upTo: 15) { !text.exists }, "the livestream did not open")
    for _ in 0 ..< 4 where !text.exists {
      XCUIRemote.shared.press(.menu)
      _ = screens.eventually(upTo: 3) { text.exists }
    }

    XCTAssertTrue(text.appears(within: 5), "Back did not return to the policy")
    XCTAssertTrue(screens.eventually(upTo: 5) { text.hasFocus }, "Back left focus on \(app.focusedButtonLabels())")
    XCTAssertTrue(screens.eventually(upTo: 5) { offset() == place }, "at \(offset()), not at \(place)")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(screens.eventually(upTo: 5) { row.hasFocus }, "Back did not return to the row")
  }
}
