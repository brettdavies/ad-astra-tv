import XCTest

@MainActor
final class MultiviewTests: MultiviewUITestCase {
  func testTwoPicturesTheSoundTheControlsFullScreenAndWatchLive() async throws {
    try await openSplit(scenario: "two-live")
    XCTAssertFalse(controlsAreOpen, "the controls opened without a press")
    XCTAssertTrue(wait { tiles.count == 2 && sound != nil }, "two tiles did not show")
    let first = try XCTUnwrap(sound)
    XCTAssertEqual(tiles.filter(\.hasSound).map(\.id), [first], "more or fewer than one tile has sound at the start")

    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait { sound != nil && sound != first }, "Right did not move the sound")
    let second = try XCTUnwrap(sound)
    XCTAssertEqual(tiles.filter(\.hasSound).map(\.id), [second], "more or fewer than one tile has sound after Right")
    XCTAssertTrue(wait { hintIsShown && fullScreenLabelIsShown }, "a press did not show the hint with Full Screen")

    pressDownForTheControls()
    XCTAssertTrue(wait { !hintIsShown }, "the hint stayed with the controls open")
    XCTAssertTrue(wait { doneLabelIsShown }, "the controls opened without Done")
    XCTAssertTrue(wait { focusIsInTheControls }, "focus did not settle in the controls")
    XCTAssertTrue(wait { element("controlsTitle").label.contains(title(of: second)) }, element("controlsTitle").label)
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait { soundHasFocus }, "focus did not return to the picture")
    XCUIRemote.shared.press(.left)
    XCTAssertTrue(wait { sound == first }, "Left did not move the sound back")
    XCTAssertTrue(wait { element("controlsTitle").label.contains(title(of: first)) }, element("controlsTitle").label)
    XCTAssertTrue(controlsAreOpen, "the controls closed when the sound moved")

    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(wait { !controlsAreOpen }, "the first Back did not close the controls")
    XCTAssertFalse(doneLabelIsShown, "Done stayed with the controls closed")
    XCTAssertTrue(readout.exists, "the first Back left the split")
    XCTAssertTrue(wait { element("tile-\(first)").hasFocus }, "focus did not return to the picture")
    XCTAssertTrue(wait { hintIsShown }, "the hint did not return with the controls closed")

    try await selectThenBackKeepsTheTile(first)
    try await watchLiveFromFullScreen()
    try await backLeavesToTheList()
  }

  func testFourPicturesPlayAndTheRemoteMovesBetweenThemAndTheButtons() async throws {
    try await openSplit(scenario: "five-live")
    XCTAssertTrue(
      wait(upTo: 20) { tiles.count == 4 && tiles.allSatisfy { $0.phase == "playing" && $0.state == "playing" } },
      "four tiles were not all playing: \(readout.value as? String ?? "")"
    )
    XCTAssertEqual(tiles.filter(\.hasSound).count, 1, "more or fewer than one tile has sound")
    XCTAssertTrue(app.staticTexts["moreLive"].exists, "no line for the fifth")

    let top = try XCTUnwrap(sound)
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { sound != nil && sound != top && soundHasFocus }, "Down did not move to the picture below")
    XCTAssertFalse(controlsAreOpen, "the first Down opened the controls")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { controlsAreOpen }, "the second Down did not open the controls")
    XCTAssertTrue(wait { focusIsInTheControls }, "focus did not settle in the controls")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait { element("tile-\(sound ?? "")").hasFocus }, "focus did not go up to the picture")
    XCTAssertTrue(controlsAreOpen, "the controls closed before the press")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { element("control-watchFromStart").hasFocus }, "the press did not go to the buttons")
    XCTAssertFalse(shellState.contains(">player"), "the press opened the picture full screen: \(shellState)")

    moveFocus(to: "control-two", pressing: .left, upTo: 8)
    XCTAssertTrue(element("control-two").hasFocus, "focus did not reach Two")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { tiles.count == 2 }, "Two did not leave two pictures")
    XCTAssertTrue(wait { element("control-two").hasFocus }, "focus left Two")
    XCTAssertTrue(element("control-two").isSelected, "Two does not read as selected")
    let offered = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'add-'")).firstMatch
    XCTAssertTrue(offered.appears(within: 5), "the row offers nothing to add with two showing")
    XCTAssertTrue(offered.label.hasPrefix("Add "), "the row reads \(offered.label)")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait { element("control-upToFour").hasFocus }, "Right did not reach Up to Four")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { tiles.count == 4 }, "Up to Four did not bring the pictures back")
    XCTAssertTrue(wait { element("control-upToFour").hasFocus }, "focus left Up to Four")
    XCTAssertTrue(element("control-upToFour").isSelected, "Up to Four does not read as selected")

    try await aBroadcastGoingLiveReplacesTheOneWithTheSound()
  }

  private func selectThenBackKeepsTheTile(_ chosen: String) async throws {
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { shellState.contains(">player") }, "Select did not open the tile full screen")
    XCTAssertTrue(wait { returnLabelIsShown }, "full screen did not show the Multiview label")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(wait { shellState.contains(">player>multiview ") }, "one Back did not return to the split")
    XCTAssertTrue(readout.appears(within: 10), "the split did not come back")
    let tile = element("tile-\(chosen)")
    XCTAssertTrue(tile.appears(within: 10), "the tile did not return")
    XCTAssertTrue(wait(until: { tile.hasFocus }, upTo: 5), "focus left the tile")
    XCTAssertEqual(sound, chosen, "the sound moved while full screen")
  }

  /// The broadcast goes live while a picture is full screen; the offer's Watch Live adds it to the split.
  private func watchLiveFromFullScreen() async throws {
    app.waitForFocus()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { shellState.contains(">player") }, "Select did not open the picture full screen")
    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(wait(upTo: 40) { app.offerIsUp }, "the offer did not appear")
    app.waitForFocus()
    // The offer's buttons report no focus, so nothing shows when Left will land; a press in its first second is dropped.
    _ = Poll.until(upTo: 1) { false }
    XCUIRemote.shared.press(.left)
    let added = { self.readout.exists && self.tiles.count == 3 }
    for _ in 0 ..< 3 where !added() {
      XCUIRemote.shared.press(.select)
      _ = wait(upTo: 4, added)
    }
    XCTAssertTrue(added(), "Watch Live did not add the broadcast: \(shellState)")
    XCTAssertEqual(sound, "sample-2", "the new picture has no sound")
    XCTAssertTrue(wait { element("tile-sample-2").hasFocus }, "focus is not on the new picture")
    XCTAssertTrue(shellState.contains("players=3"), shellState)
  }

  private func backLeavesToTheList() async throws {
    app.waitForFocus()
    for _ in 0 ..< 3 where !gallery.exists {
      XCUIRemote.shared.press(.menu)
      _ = gallery.appears(within: 5)
    }
    XCTAssertTrue(gallery.exists, "Back did not show the list")
    XCTAssertTrue(wait { shellState.contains("players=0") }, "a player stayed open after Back: \(shellState)")
  }

  private func aBroadcastGoingLiveReplacesTheOneWithTheSound() async throws {
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(wait { !controlsAreOpen }, "Back did not close the controls")
    let ids = tiles.map(\.id)
    XCTAssertTrue(wait { element("tile-\(sound ?? "")").hasFocus }, "focus did not return to the picture")
    try await DevServer.control(["golive": "sample-2"])
    let line = app.staticTexts["liveLine"]
    XCTAssertTrue(line.appears(within: 30), "no line for the broadcast that went live")
    XCTAssertEqual(line.label, "Sample Flight 2 is live.", "the line names another broadcast")
    XCTAssertEqual(tiles.map(\.id), ids, "the line changed the pictures")
    for _ in 0 ..< 2 where !controlsAreOpen {
      XCUIRemote.shared.press(.down)
      _ = wait(upTo: 3) { controlsAreOpen }
    }
    XCTAssertTrue(controlsAreOpen, "Down did not open the controls")
    XCTAssertTrue(wait { element("add-sample-2").hasFocus }, "focus did not go to the new broadcast")
    XCTAssertTrue(
      element("add-sample-2").label.hasPrefix("Replace with Sample Flight 2"), element("add-sample-2").label
    )
  }
}
