import XCTest

extension MultiviewUITestCase {
  /// Up from the bar's own focus, then a bounded walk along its items until `reached` holds.
  func walkTheBar(until reached: () -> Bool) {
    XCUIRemote.shared.press(.up)
    for press in [XCUIRemote.Button.right, .right, .left, .left, .left, .left] where !reached() {
      XCUIRemote.shared.press(press)
      _ = wait(upTo: 1) { reached() }
    }
  }

  /// Opens Multiview from the Gallery's button on the only broadcast of a library that also holds posted videos.
  func openTheSplitFromTheGalleryButton() async throws {
    try await DevServer.control(["scenario": "extras"])
    app.launch()
    XCTAssertTrue(gallery.waitForExistence(timeout: 15), "no list")
    XCTAssertTrue(app.buttons["sample-3"].appears(within: 10), "the only broadcast did not appear")
    XCUIRemote.shared.press(.up)
    moveFocus(to: "galleryMultiview", pressing: .right, upTo: 4)
    XCTAssertTrue(element("galleryMultiview").hasFocus, "focus did not reach the Multiview button")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(readout.waitForExistence(timeout: 20), "the split did not open")
  }
}

@MainActor
final class AddVideoEmptyTests: MultiviewUITestCase {
  func testWithOnlyPostedVideosLeftToAddTheAddVideoRowSaysTheyAreOffInSettings() async throws {
    try await openTheSplitFromTheGalleryButton()

    let empty = element("addVideoEmpty")
    XCTAssertTrue(wait { controlsAreOpen }, "the controls did not open")
    XCTAssertTrue(empty.waitForExistence(timeout: 5), "the row has no words")
    XCTAssertEqual(empty.label, "Posted videos are off in Settings.")
    XCTAssertFalse(empty.hasFocus, "the words took focus")
    XCTAssertTrue(wait { focusIsInTheControls }, "focus did not go to the buttons")
  }
}
