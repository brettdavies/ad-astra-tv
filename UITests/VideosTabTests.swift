import XCTest

@MainActor
final class VideosTabTests: XCTestCase {
  private let app = XCUIApplication()
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var bar: XCUIElement { app.otherElements["Media Controls"] }
  private var tab: XCUIElement { app.descendants(matching: .any)["videosTab"] }
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES", "-AATShowsVideos", "YES"]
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
    XCTAssertTrue(gallery.appears(within: 15), "no list")
    app.open(URL(string: "adastratv://play/sample-3")!)
    XCTAssertTrue(position.appears(within: 15), "no player")
    XCTAssertTrue(eventually(20) { self.seconds() >= 3 && !self.bar.exists }, "the transport bar did not hide")
    app.dismissTheOffer()
  }

  private func openTheVideosTab() {
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(app.otherElements["AVInfoPanelDescriptionView"].appears(within: 5), "the panel did not open")
    app.waitForFocusInPanel()
    for _ in 0 ..< 3 where !tab.exists {
      XCUIRemote.shared.press(.right)
      _ = tab.appears(within: 2)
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
    let label = app.buttons["sample-1"].label
    XCTAssertTrue(label.hasPrefix("Sample Flight 1, "), label)
    XCTAssertFalse(label.contains("Broadcast"), "the still names its kind: \(label)")
    XCTAssertEqual(app.buttons["sample-3"].frame.minX, 380, accuracy: 2, "the row does not start at 80")
    XCTAssertEqual(app.buttons["sample-7"].frame.maxX, 1840, accuracy: 2, "the sixth picture does not end at 1840")
    XCTAssertFalse(app.buttons["allVideos"].exists, "the panel has an All Videos still")

    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(bar.appears(within: 5), "Back from the tab did not return to the transport bar")
    XCTAssertFalse(tab.exists)
    app.waitForFocus()
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(bar.vanishes(within: 5), "the second Back left the bar up")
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

    XCTAssertTrue(tab.vanishes(within: 5), "the panel stayed open")
    XCTAssertTrue(position.exists, "the player left")
    XCTAssertEqual(leaves(), 0)
  }

  func testAnotherVideoPlaysAndTheFirstOnesPlaceIsSaved() async throws {
    executionTimeAllowance = 170
    try await watchRecording()
    XCTAssertTrue(eventually(25) { self.seconds() >= 12 }, "the video did not play for 12 seconds")

    openTheVideosTab()
    XCTAssertTrue(eventually(5) { self.app.buttons["sample-1"].hasFocus }, "focus did not start on the first still")
    XCUIRemote.shared.press(.select)

    XCTAssertTrue(eventually(15) { !self.tab.exists && self.seconds() < 10 }, "the other video did not start")
    XCTAssertTrue(eventually(10) { self.seconds() >= 2 }, "the other video is not playing")
    pressBackUntilTheGallery(in: app)
    XCTAssertTrue(gallery.exists, "Back did not reach the list")
    XCTAssertTrue(eventually(5) { self.app.buttons["sample-1"].hasFocus }, "focus is not on the video that played")
    XCTAssertTrue(app.buttons["sample-3"].label.hasSuffix("left"), app.buttons["sample-3"].label)
  }
}
