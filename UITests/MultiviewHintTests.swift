import XCTest

@MainActor
final class MultiviewHintTests: MultiviewUITestCase {
  func testTheHintFadesAfterEightSecondsAloneAndComesBackOnAPress() async throws {
    try await openSplit(scenario: "two-live")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait { hintIsShown }, "a press did not show the hint")
    XCTAssertTrue(wait(upTo: 25) { !hintIsShown }, "the hint stayed past the eight seconds")
    XCUIRemote.shared.press(.left)
    XCTAssertTrue(wait { hintIsShown }, "a press did not bring the hint back")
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
