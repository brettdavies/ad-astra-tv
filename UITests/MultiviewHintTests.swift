import XCTest

@MainActor
final class MultiviewHintTests: MultiviewUITestCase {
  private func keepHintScreen(_ title: String) {
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = title
    shot.lifetime = .keepAlways
    add(shot)
  }

  func testTheHintFadesAfterEightSecondsAloneAndComesBackOnAPress() async throws {
    try await openSplit(scenario: "two-live")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait { hintIsShown }, "a press did not show the hint")
    keepHintScreen("hint, two pictures")
    XCTAssertTrue(wait(upTo: 25) { !hintIsShown }, "the hint stayed past the eight seconds")
    XCUIRemote.shared.press(.left)
    XCTAssertTrue(wait { hintIsShown }, "a press did not bring the hint back")
  }
}
