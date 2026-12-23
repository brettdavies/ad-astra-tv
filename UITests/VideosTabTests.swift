import XCTest

@MainActor
final class VideosTabTests: XCTestCase {
  private let app = XCUIApplication()
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var bar: XCUIElement { app.otherElements["Media Controls"] }
  private var tab: XCUIElement { app.descendants(matching: .any)["videosTab"] }
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private func filter(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func seconds() -> Double { Double(position.value as? String ?? "") ?? 0 }

  private func leaves() -> Int {
    let value = app.otherElements["controlsState"].value as? String ?? ""
    let field = value.split(separator: " ").first { $0.hasPrefix("leaves=") }
    return Int(field?.dropFirst("leaves=".count) ?? "") ?? -1
  }

  private func watchRecording() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(gallery.waitForExistence(timeout: 15), "no list")
    app.open(URL(string: "adastratv://video/sample-3")!)
    XCTAssertTrue(position.waitForExistence(timeout: 15), "no player")
    XCTAssertTrue(eventually(20) { self.seconds() >= 3 && !self.bar.exists }, "the transport bar did not hide")
  }

  private func openTheVideosTab() {
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(app.otherElements["AVInfoPanelDescriptionView"].waitForExistence(timeout: 5), "the panel did not open")
    for _ in 0 ..< 3 where !tab.exists {
      XCUIRemote.shared.press(.right)
      _ = tab.waitForExistence(timeout: 2)
    }
    XCTAssertTrue(tab.exists, "the Videos tab did not show")
    XCUIRemote.shared.press(.down)
  }

  func testTheVideoKeepsPlayingThroughTheTabAndBackStepsOutOneLevelAtATime() async throws {
    try await watchRecording()

    openTheVideosTab()
    XCTAssertTrue(eventually(5) { self.app.buttons["sample-1"].hasFocus }, "focus did not start on the first still")
    let before = seconds()
    XCTAssertTrue(eventually(8) { self.seconds() > before + 2 }, "the position stopped while the tab was open")
    XCTAssertEqual(app.buttons["sample-3"].frame.width, 260, accuracy: 2, "the still is not 260 wide")
    XCTAssertEqual(app.buttons["sample-1"].label, "Sample Flight 1, Broadcast", "the still reads differently here")
    XCTAssertFalse(app.buttons["allVideos"].exists, "the panel has an All Videos still")

    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(bar.waitForExistence(timeout: 5), "Back from the tab did not return to the transport bar")
    XCTAssertFalse(tab.exists)
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(bar.waitForNonExistence(timeout: 5), "the second Back left the bar up")
    XCTAssertEqual(leaves(), 0, "Back left the player")
    XCTAssertTrue(position.exists)
  }

  func testChoosingTheVideoNowPlayingClosesThePanelAndKeepsPlaying() async throws {
    try await watchRecording()
    openTheVideosTab()
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(eventually(5) { self.app.buttons["sample-3"].hasFocus }, "the playing video has no focus")
    XCTAssertTrue(app.buttons["sample-3"].label.hasSuffix(", playing"), app.buttons["sample-3"].label)

    XCUIRemote.shared.press(.select)

    XCTAssertTrue(tab.waitForNonExistence(timeout: 5), "the panel stayed open")
    XCTAssertTrue(position.exists, "the player left")
    XCTAssertEqual(leaves(), 0)
  }

  func testAFilterOffThenAnotherVideoPlaysAndTheFirstOnesPlaceIsSaved() async throws {
    executionTimeAllowance = 170
    try await watchRecording()
    XCTAssertTrue(eventually(25) { self.seconds() >= 12 }, "the video did not play for 12 seconds")

    openTheVideosTab()
    XCUIRemote.shared.press(.left)
    XCTAssertTrue(eventually(5) { self.filter("filterBroadcasts").hasFocus }, "Left did not reach the filters")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(eventually(5) { self.filter("filterVideos").hasFocus }, "Down did not reach the Videos filter")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually(5) { self.app.buttons["sample-6"].exists == false }, "the filter did not hide the videos")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(eventually(5) { self.app.buttons["sample-1"].hasFocus }, "Right did not reach the first still")
    XCUIRemote.shared.press(.select)

    XCTAssertTrue(eventually(15) { !self.tab.exists && self.seconds() < 10 }, "the other video did not start")
    XCTAssertTrue(eventually(10) { self.seconds() >= 2 }, "the other video is not playing")
    for _ in 0 ..< 3 where !gallery.exists {
      XCUIRemote.shared.press(.menu)
      _ = gallery.waitForExistence(timeout: 4)
    }
    XCTAssertTrue(gallery.exists, "Back did not reach the list")
    XCTAssertTrue(eventually(5) { self.app.buttons["sample-1"].hasFocus }, "focus is not on the video that played")
    XCTAssertTrue(app.buttons["sample-3"].label.hasSuffix("left"), app.buttons["sample-3"].label)
  }
}
