import XCTest

@MainActor
final class MissionTests: XCTestCase {
  func testSelectOnAStillOpensThePageWatchPlaysAndEachBackReturnsToWhatWasPressed() async throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    let page = app.descendants(matching: .any)["mission"]
    let watch = app.buttons["mission-first"]
    let position = app.otherElements["playerPosition"]
    try await openTheGallery(app, scenario: "nothing-live", extra: ["-AATReset", "YES"])
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(eventually { app.buttons["sample-3"].hasFocus }, "Right did not move focus")

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(page.appears(within: 5), "Select did not open the page")
    XCTAssertTrue(eventually { watch.hasFocus }, "Watch has no focus")
    XCTAssertEqual(watch.label, "Watch")
    XCTAssertFalse(position.exists, "the page started the video")

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(position.appears(within: 15), "Watch did not play the video")
    pressBackUntil(page, in: app)
    XCTAssertTrue(eventually { watch.hasFocus }, "focus did not return to Watch")

    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(eventually(10) { app.buttons["sample-3"].hasFocus }, "Back did not return to the still")
  }
}
