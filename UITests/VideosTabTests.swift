import XCTest

@MainActor
final class VideosTabTests: XCTestCase {
  private let app = XCUIApplication()
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var bar: XCUIElement { app.otherElements["Media Controls"] }
  private var panel: XCUIElement { app.otherElements["AVInfoPanelDescriptionView"] }
  private var tab: XCUIElement { app.descendants(matching: .any)["videosTab"] }
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES", "-AATShowsVideos", "YES"]
  }

  private func seconds() -> Double { Double(position.value as? String ?? "") ?? 0 }

  private func watchRecording() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15), "no list")
    app.open(URL(string: "adastratv://play/sample-3")!)
    XCTAssertTrue(position.appears(within: 15), "no player")
    XCTAssertTrue(eventually(20) { self.seconds() >= 3 && !self.bar.exists }, "the transport bar did not hide")
  }

  /// A place under a minute counts as none, so the video is skipped ahead ten seconds at a time to a place that is kept.
  private func skipPastAMinute() {
    for _ in 0 ..< 10 where seconds() < 62 {
      let before = seconds()
      app.waitForFocus()
      XCUIRemote.shared.press(.right)
      _ = eventually(3) { self.seconds() >= before + 8 }
    }
    XCTAssertGreaterThanOrEqual(seconds(), 62, "skipping ahead did not get past a minute")
    XCTAssertTrue(eventually(10) { !self.bar.exists }, "the transport bar did not hide after the skips")
  }

  private func focusTheFirstStill() {
    let first = app.buttons["sample-1"]
    _ = eventually(5) { !self.app.focusedButtonLabels().isEmpty }
    for _ in 0 ..< 3 where !first.hasFocus {
      XCUIRemote.shared.press(.left)
      _ = eventually(1.5) { first.hasFocus }
    }
    XCTAssertTrue(first.hasFocus, "focus never reached the first still")
  }

  private func openTheVideosTab() {
    for _ in 0 ..< 3 where !panel.exists && !tab.exists {
      app.waitForFocus()
      XCUIRemote.shared.press(.down)
      _ = eventually(4) { self.panel.exists || self.tab.exists }
    }
    XCTAssertTrue(panel.exists || tab.exists, "the panel did not open")
    app.waitForFocusInPanel()
    for _ in 0 ..< 3 where !tab.exists {
      XCUIRemote.shared.press(.right)
      _ = tab.appears(within: 2)
    }
    XCTAssertTrue(tab.exists, "the Videos tab did not show")
    XCUIRemote.shared.press(.down)
  }

  func testTheVideoKeepsPlayingThroughTheTabAndChoosingAnotherOneStartsItAndSavesThePlace() async throws {
    try await watchRecording()
    let playingSince = Date()
    skipPastAMinute()

    openTheVideosTab()
    XCTAssertTrue(eventually(5) { self.app.buttons["sample-1"].hasFocus }, "focus did not start on the first still")
    let before = seconds()
    XCTAssertTrue(eventually(8) { self.seconds() > before + 2 }, "the position stopped while the tab was open")
    let label = app.buttons["sample-1"].label
    XCTAssertTrue(label.hasPrefix("Sample Flight 1, "), label)
    XCTAssertFalse(label.contains("Broadcast"), "the still names its kind: \(label)")
    XCTAssertFalse(app.buttons["allVideos"].exists, "the panel has an All Videos still")

    XCUIRemote.shared.press(.right)
    XCTAssertTrue(eventually(5) { self.app.buttons["sample-3"].hasFocus }, "the playing video has no focus")
    XCTAssertTrue(app.buttons["sample-3"].label.hasSuffix(", playing"), app.buttons["sample-3"].label)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(tab.vanishes(within: 5), "the panel stayed open")
    XCTAssertTrue(position.exists, "the player left")
    XCTAssertEqual(app.controlsField("leaves"), 0, "choosing the playing video left the player")

    XCTAssertTrue(
      eventually(25) { Date().timeIntervalSince(playingSince) >= 9 && self.seconds() >= 62 },
      "the video did not play on past a minute"
    )
    openTheVideosTab()
    focusTheFirstStill()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually(15) { !self.tab.exists && self.seconds() < 10 }, "the other video did not start")
    XCTAssertTrue(eventually(10) { self.seconds() >= 2 }, "the other video is not playing")

    pressBackUntilTheGallery(in: app)
    XCTAssertTrue(gallery.exists, "Back did not reach the list")
    XCTAssertTrue(eventually(5) { self.app.buttons["sample-1"].hasFocus }, "focus is not on the video that played")
    XCTAssertTrue(app.buttons["sample-3"].label.hasSuffix("left"), app.buttons["sample-3"].label)
  }
}
