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
    XCTAssertTrue(readout.waitForExistence(timeout: 10))
    XCTAssertEqual(sound, chosen, "the sound moved while full screen")
    XCTAssertTrue(
      app.descendants(matching: .any)["tile-\(chosen)"].waitForExistence(timeout: 10), "the tile did not return"
    )
    XCTAssertTrue(app.descendants(matching: .any)["tile-\(chosen)"].hasFocus, "focus left the tile")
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
    XCTAssertTrue(gallery.waitForExistence(timeout: 10), "Back did not show the list")
    XCTAssertTrue(shellState.contains("players=0"), shellState)
  }

  func testTheListButtonOpensTheSplitWithTheFocusedVideoFirst() async throws {
    try await openOneVideo()
    XCTAssertTrue(wait { tiles.first?.id == "sample-1" }, "the first video did not come first")
  }
}
