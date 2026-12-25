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

  /// Opens Multiview from a past launch's player with Broadcasts and Videos off and nothing live. The relaunch that a
  /// link brings resets the saved choice, so the kinds go off from the player's Videos tab.
  func openTheSplitWithBothKindsOff() async throws {
    let position = app.otherElements["playerPosition"]
    let bar = app.otherElements["Media Controls"]
    func seconds() -> Double { Double(position.value as? String ?? "") ?? 0 }
    try await DevServer.control(["scenario": "past-launch"])
    app.launchArguments += ["-AATShowsVideos", "YES"]
    app.launch()
    XCTAssertTrue(gallery.waitForExistence(timeout: 15), "no list")
    try app.open(XCTUnwrap(URL(string: "adastratv://play/sample-1")))
    XCTAssertTrue(position.waitForExistence(timeout: 15), "the player did not open")
    XCTAssertTrue(wait(upTo: 30) { seconds() >= 3 && !bar.exists }, "the transport bar did not hide")
    app.dismissTheOffer()
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(app.otherElements["AVInfoPanelDescriptionView"].appears(within: 5), "the panel did not open")
    app.waitForFocusInPanel()
    let tab = element("videosTab")
    for _ in 0 ..< 3 where !tab.exists {
      XCUIRemote.shared.press(.right)
      _ = tab.appears(within: 2)
    }
    XCTAssertTrue(tab.exists, "the Videos tab did not show")
    XCUIRemote.shared.press(.down)
    XCUIRemote.shared.press(.left)
    XCTAssertTrue(wait(upTo: 5) { element("filterBroadcasts").hasFocus }, "Left did not reach the filters")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(upTo: 5) { element("filterBroadcasts").value as? String == "off" }, "Broadcasts did not turn off")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(upTo: 5) { element("filterVideos").hasFocus }, "Down did not reach Videos")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(upTo: 5) { element("filterVideos").value as? String == "off" }, "Videos did not turn off")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(bar.appears(within: 5), "Back from the tab did not return to the transport bar")
    app.waitForFocus()
    XCTAssertTrue(wait { barItem.exists }, "the bar has no button for the split")
    walkTheBar { barItemFocused }
    XCTAssertTrue(barItemFocused, "focus did not reach the button")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(readout.waitForExistence(timeout: 20), "the split did not open")
  }
}

@MainActor
final class AddVideoEmptyTests: MultiviewUITestCase {
  func testWithBothKindsOffAndNothingLiveTheAddVideoRowSaysWhy() async throws {
    try await openTheSplitWithBothKindsOff()

    let empty = element("addVideoEmpty")
    XCTAssertTrue(wait { controlsAreOpen }, "the controls did not open")
    XCTAssertTrue(empty.waitForExistence(timeout: 5), "the row has no words")
    XCTAssertEqual(empty.label, "Nothing to add. Broadcasts and Videos are off.")
    XCTAssertFalse(empty.hasFocus, "the words took focus")
    XCTAssertTrue(wait { focusIsInTheControls }, "focus did not go to the buttons")
  }
}
