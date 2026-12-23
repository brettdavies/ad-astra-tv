import XCTest

@MainActor
final class MultiviewTests: XCTestCase {
  private let app = XCUIApplication()
  private var readout: XCUIElement { app.otherElements["multiviewState"] }
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var shellState: String { app.otherElements["shellState"].value as? String ?? "" }

  private struct Tile {
    let id: String
    let phase: String
    let state: String
    let hasSound: Bool
  }

  private var sound: String? {
    field("sound=").flatMap { $0 == "none" ? nil : $0 }
  }

  private var tiles: [Tile] {
    guard let list = field("tiles=") else { return [] }
    return list.split(separator: ",").compactMap { entry in
      let parts = entry.split(separator: ":").map(String.init)
      guard parts.count == 4 else { return nil }
      return Tile(id: parts[0], phase: parts[1], state: parts[2], hasSound: parts[3] == "sound")
    }
  }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func openSplit(scenario: String) async throws {
    try await DevServer.control(["scenario": scenario])
    app.launch()
    XCTAssertTrue(readout.waitForExistence(timeout: 20), "the split did not open")
  }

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
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(gallery.waitForExistence(timeout: 15))
    let button = app.buttons["galleryMultiview"]
    XCTAssertTrue(button.waitForExistence(timeout: 10), "the list has no button for it")
    XCUIRemote.shared.press(.up)
    for _ in 0 ..< 4 where !button.hasFocus {
      XCUIRemote.shared.press(.right)
      _ = wait(upTo: 1) { button.hasFocus }
    }
    XCTAssertTrue(button.hasFocus, "focus did not reach the button")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(readout.waitForExistence(timeout: 20), "the split did not open")
    XCTAssertTrue(wait { tiles.first?.id == "sample-1" }, "the first video did not come first")
  }

  private func field(_ name: String) -> String? {
    (readout.value as? String)?.split(separator: " ").first { $0.hasPrefix(name) }.map { String($0.dropFirst(name.count)) }
  }

  private func wait(upTo limit: TimeInterval = 15, _ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(limit)
    while Date() < deadline {
      if condition() { return true }
      Thread.sleep(forTimeInterval: 0.25)
    }
    return false
  }
}
