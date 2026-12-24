import XCTest

@MainActor
final class MultiviewTests: MultiviewUITestCase {
  func testRightMovesTheSoundAndExactlyOneTileIsUnmuted() async throws {
    try await openSplit(scenario: "two-live")
    XCTAssertTrue(wait { tiles.count == 2 && sound != nil }, "two tiles did not show")
    let first = try XCTUnwrap(sound)
    XCTAssertEqual(tiles.filter(\.hasSound).map(\.id), [first])
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait { sound != nil && sound != first }, "Right did not move the sound")
    XCTAssertEqual(tiles.filter(\.hasSound).map(\.id), [sound ?? ""], "more or fewer than one tile has sound")
  }

  func testSelectThenBackKeepsFocusOnTheSameTile() async throws {
    try await openSplit(scenario: "two-live")
    XCTAssertTrue(wait { tiles.count == 2 && sound != nil })
    let first = try XCTUnwrap(sound)
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait { sound != nil && sound != first }, "Right did not move the sound")
    let chosen = try XCTUnwrap(sound)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { shellState.contains(">player") }, "Select did not open the tile full screen")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(wait { shellState.contains(">player>multiview ") }, "one Back did not return to the split")
    XCTAssertTrue(readout.appears(within: 10))
    let tile = app.descendants(matching: .any)["tile-\(chosen)"]
    XCTAssertTrue(tile.appears(within: 10), "the tile did not return")
    XCTAssertTrue(wait(until: { tile.hasFocus }, upTo: 5), "focus left the tile")
    XCTAssertEqual(sound, chosen, "the sound moved while full screen")
  }

  func testFourTilesPlayWithinTwentySecondsAndOneLineSaysHowManyMoreAreLive() async throws {
    try await openSplit(scenario: "five-live")
    XCTAssertTrue(
      wait(upTo: 20) { tiles.count == 4 && tiles.allSatisfy { $0.phase == "playing" && $0.state == "playing" } },
      "four tiles were not all playing: \(readout.value as? String ?? "")"
    )
    XCTAssertEqual(tiles.filter(\.hasSound).count, 1)
    XCTAssertTrue(app.staticTexts["moreLive"].exists, "no line for the fifth")
    XCTAssertTrue((app.staticTexts["moreLive"].label).hasPrefix("1 more"), app.staticTexts["moreLive"].label)
  }

  func testBackFromTheSplitShowsTheList() async throws {
    try await openSplit(scenario: "two-live")
    XCTAssertTrue(wait { tiles.count == 2 })
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(gallery.appears(within: 10), "Back did not show the list")
    XCTAssertTrue(wait { shellState.contains("players=0") }, shellState)
  }

  func testWithVideosOffOnTheListTheAddVideoRowShowsNoPostedVideo() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launchArguments += ["-AATShowsVideos", "YES"]
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15))
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait { element("filterBroadcasts").hasFocus }, "Up did not reach the filters")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait { element("filterVideos").hasFocus }, "Right did not reach the Videos filter")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { element("filterVideos").value as? String == "off" }, "the Videos filter did not turn off")
    moveFocus(to: "galleryMultiview", pressing: .right, upTo: 4)
    XCTAssertTrue(element("galleryMultiview").hasFocus, "focus did not reach the button")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(readout.appears(within: 20), "the split did not open")
    XCTAssertTrue(wait { controlsAreOpen }, "the controls did not open")
    XCTAssertTrue(element("add-sample-7").appears(within: 10), "the row did not show the broadcast after the posted video")
    XCTAssertFalse(element("add-sample-6").exists, "the row shows a posted video")
  }

  func testTheListButtonOpensTheSplitWithTheFocusedVideoFirst() async throws {
    try await openOneVideo()
    XCTAssertTrue(wait { tiles.first?.id == "sample-1" }, "the first video did not come first")
  }
}
