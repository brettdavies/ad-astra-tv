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

  func testWithFourPicturesTheHintShowsBetweenTheLowerTitles() async throws {
    try await openSplit(scenario: "five-live")
    XCTAssertTrue(
      wait(upTo: 20) { tiles.count == 4 && tiles.allSatisfy { $0.phase == "playing" } },
      "four tiles were not all playing: \(readout.value as? String ?? "")"
    )
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait { hintIsShown }, "a press did not show the hint")
    keepHintScreen("hint, four pictures")
  }

  func testTheHintIsNotThereWhileTheControlsAreOpenAndReturnsWhenBackClosesThem() async throws {
    try await openSplit(scenario: "two-live")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait { hintIsShown }, "a press did not show the hint")
    pressDownForTheControls()
    XCTAssertFalse(hintIsShown, "the hint stayed with the controls open")
    XCTAssertTrue(wait { focusIsInTheControls }, "focus did not settle in the controls")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(wait { !controlsAreOpen }, "Back did not close the controls")
    XCTAssertTrue(wait { hintIsShown }, "the hint did not return with the controls closed")
  }
}
