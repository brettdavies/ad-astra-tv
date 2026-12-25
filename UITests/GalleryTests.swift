import XCTest

@MainActor
final class GalleryTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var watchLive: XCUIElement { app.buttons["watchLive"] }
  private var topButtonHasFocus: Bool {
    ["galleryMultiview", "nextLaunchButton", "watchLive", "settingsButton"].contains { app.buttons[$0].hasFocus }
  }

  private var liveWords: XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH 'Live now'")).firstMatch
  }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES", "-AATShowsVideos", "YES"]
  }

  private func openGallery(scenario: String, extra: [String] = []) async throws {
    try await DevServer.control(["scenario": scenario])
    app.launchArguments += extra
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15), "the Gallery did not appear")
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 10), "the first still did not appear")
    XCTAssertTrue(wait(until: { self.app.buttons["sample-1"].hasFocus }, upTo: 5), "the first still did not get focus")
  }

  func testTheRowHoldsTwentyStillsNewestFirstAndEachReadsItsDay() async throws {
    try await openGallery(scenario: "nothing-live")

    let stills = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'sample-'"))
    XCTAssertEqual(stills.count, 20)
    XCTAssertTrue(app.buttons["sample-21"].exists, "the 20th video has no still")
    XCTAssertFalse(app.buttons["sample-22"].exists, "a 21st still is in the row")
    XCTAssertTrue(app.buttons["sample-1"].label.hasPrefix("Sample Flight 1, "), app.buttons["sample-1"].label)
    XCTAssertFalse(app.buttons["sample-1"].label.contains("posted video"), app.buttons["sample-1"].label)
    XCTAssertTrue(app.buttons["sample-6"].label.hasPrefix("Sample Film 6, posted video, "), app.buttons["sample-6"].label)
    for id in ["sample-1", "sample-6"] {
      XCTAssertFalse(app.buttons[id].label.contains("Broadcast"), "the old kind word is still said: \(app.buttons[id].label)")
    }
    XCTAssertTrue(app.buttons["sample-1"].hasFocus, "the first still does not have focus")
    XCTAssertLessThan(app.buttons["sample-1"].frame.minX, app.buttons["sample-3"].frame.minX)
    XCTAssertEqual(app.buttons["sample-3"].frame.width, 320, accuracy: 24, "the still is not 320 wide")
  }

  func testANewInstallShowsBroadcastsAndNoPostedVideo() async throws {
    app.launchArguments = ["-AATReset", "YES"]
    try await openGallery(scenario: "nothing-live")

    let stills = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'sample-'"))
    XCTAssertEqual(stills.count, 20)
    XCTAssertFalse(app.buttons["sample-6"].exists, "a Posted Video is in the row")
    XCTAssertTrue(app.buttons["sample-7"].exists, "the broadcast after the Posted Video is missing")
    XCTAssertEqual(stills.matching(NSPredicate(format: "label CONTAINS ', posted video'")).count, 0)
  }

  func testTheLargestTextShowsFourStillsAcross() async throws {
    try await openGallery(scenario: "nothing-live", extra: ["-AATTextSize", "largest"])

    let third = app.buttons["sample-3"].frame
    XCTAssertEqual(third.width, 410, accuracy: 2, "the still is not 410 wide")
    XCTAssertEqual(third.minX, 530, accuracy: 2, "the second still is not one slot from the first")
    XCTAssertLessThanOrEqual(app.buttons["sample-5"].frame.maxX, 1840.5, "the fourth still is cut off")
    XCTAssertGreaterThanOrEqual(app.buttons["sample-6"].frame.minX, 1839.5, "a fifth still is across the row")
    XCTAssertLessThanOrEqual(app.buttons["sample-3"].frame.maxY, 1020.5, "the row is below the safe area")
  }

  func testTheTopBandFitsAtTheLargestTextWithTheNextLaunchButton() async throws {
    try await openGallery(scenario: "nothing-live", extra: ["-AATTextSize", "largest"])

    let parts = ["galleryMultiview", "settingsButton", "nextLaunchButton"]
    let frames = parts.map { ($0, app.descendants(matching: .any)[$0].frame) }
    for (name, frame) in frames {
      XCTAssertFalse(frame.isEmpty, "\(name) has no frame")
      XCTAssertGreaterThanOrEqual(frame.minX, 79.5, "\(name) is left of the safe area")
      XCTAssertLessThanOrEqual(frame.maxX, 1840.5, "\(name) is right of the safe area")
    }
    XCTAssertEqual(frames[0].1.minX, 80, accuracy: 2, "the buttons do not start at the left margin")
    XCTAssertEqual(frames[2].1.maxX, 1840, accuracy: 2, "the next launch button does not end at the right margin")
    for (index, first) in frames.enumerated() {
      for second in frames[(index + 1)...] {
        XCTAssertFalse(first.1.intersects(second.1), "\(first.0) \(first.1) overlaps \(second.0) \(second.1)")
      }
    }
    XCTAssertLessThanOrEqual(frames[2].1.width, 620.5, "the next launch button is wider than its limit")
  }

  func testGoingLiveKeepsFocusOnTheSameVideoShowsTheNoticeThenItsWordsLeave() async throws {
    try await openGallery(scenario: "nothing-live")
    for _ in 0 ..< 3 { XCUIRemote.shared.press(.right) }
    let fourth = app.buttons["sample-5"]
    XCTAssertTrue(wait(until: { fourth.hasFocus }, upTo: 5), "the fourth still did not get focus")
    let before = fourth.frame
    XCTAssertFalse(watchLive.exists)

    try await DevServer.control(["golive": "sample-2"])

    XCTAssertTrue(watchLive.appears(within: 30), "the notice did not show")
    XCTAssertTrue(liveWords.appears(within: 5), "the notice has no words")
    XCTAssertEqual(watchLive.label, "Watch Live, Sample Flight 2")
    XCTAssertTrue(app.buttons["sample-2"].appears(within: 5), "the live still was not added")
    XCTAssertTrue(fourth.hasFocus, "focus moved when something went live")
    XCTAssertEqual(fourth.frame.minX, before.minX, accuracy: 1, "the row jumped")
    XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'sample-'")).count, 20)

    XCTAssertTrue(wait(until: { !self.liveWords.exists }, upTo: 25), "the words did not leave")
    XCTAssertTrue(watchLive.exists, "the button left with the words")
    XCTAssertTrue(fourth.hasFocus, "focus moved when the words left")
  }

  func testBackFromDeepInTheRowReturnsToTheFirstStillThenLeavesTheApp() async throws {
    try await openGallery(scenario: "nothing-live")
    for _ in 0 ..< 9 { XCUIRemote.shared.press(.right) }
    XCTAssertTrue(wait(until: { self.app.buttons["sample-11"].hasFocus }, upTo: 5), "the tenth still did not get focus")

    XCUIRemote.shared.press(.menu)

    XCTAssertTrue(wait(until: { self.app.buttons["sample-1"].hasFocus }, upTo: 5), "Back did not return to the first still")
    XCTAssertEqual(app.state, .runningForeground, "Back left the app from deep in the row")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "Back from the first still did not leave the app")
  }

  func testBackFromAButtonLeavesTheApp() async throws {
    try await openGallery(scenario: "nothing-live")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(until: { self.topButtonHasFocus }, upTo: 5), "Up did not reach a button")

    XCUIRemote.shared.press(.menu)

    XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "Back from a button did not leave the app")
  }

  func testPlayPauseOnAStillPlaysIt() async throws {
    try await openGallery(scenario: "nothing-live")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait(until: { self.app.buttons["sample-3"].hasFocus }, upTo: 5))

    XCUIRemote.shared.press(.playPause)

    XCTAssertTrue(position.appears(within: 15), "the video did not play")
    XCTAssertFalse(gallery.exists)
  }

  func testBackFromAPlayedVideoLandsOnThatStill() async throws {
    try await openGallery(scenario: "nothing-live")
    for _ in 0 ..< 3 { XCUIRemote.shared.press(.right) }
    XCTAssertTrue(wait(until: { self.app.buttons["sample-5"].hasFocus }, upTo: 5), "the fourth still did not get focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(position.appears(within: 15), "the video did not play")

    pressBackUntilTheGallery(in: app)

    XCTAssertTrue(gallery.exists, "Back did not return to the Gallery")
    XCTAssertTrue(wait(until: { self.app.buttons["sample-5"].hasFocus }, upTo: 5), "focus did not return to the played still")
  }

  func testDownFromAButtonReturnsToTheStillThatHadFocus() async throws {
    try await openGallery(scenario: "nothing-live")
    for _ in 0 ..< 3 { XCUIRemote.shared.press(.right) }
    XCTAssertTrue(wait(until: { self.app.buttons["sample-5"].hasFocus }, upTo: 5), "the fourth still did not get focus")

    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(until: { self.topButtonHasFocus }, upTo: 5), "Up did not reach a button")
    _ = wait(until: { false }, upTo: 1)
    XCUIRemote.shared.press(.down)

    XCTAssertTrue(wait(until: { self.app.buttons["sample-5"].hasFocus }, upTo: 5), "Down did not return to the same still")
  }

  func testLongTitlesLeaveNoButtonOverlappingAnotherOrTheTitleAndStayInTheSafeArea() async throws {
    try await reachGalleryWithTheNoticeWords(extra: [])
    assertLayout(at: "normal text")
    app.terminate()

    try await reachGalleryWithTheNoticeWords(extra: ["-AATTextSize", "largest"])
    assertLayout(at: "the largest text")
  }

  private func reachGalleryWithTheNoticeWords(extra: [String]) async throws {
    try await DevServer.control(["scenario": "long-titles"])
    app.launchArguments = ["-AATReset", "YES"] + extra
    app.launch()
    XCTAssertTrue(position.appears(within: 20), "the live video did not open")
    pressBackUntilTheGallery(in: app)
    XCTAssertTrue(gallery.exists, "Back did not reach the Gallery")
    XCTAssertTrue(watchLive.appears(within: 10), "the live button is missing")
    try await DevServer.control(["golive": "sample-4"])
    XCTAssertTrue(liveWords.appears(within: 30), "the notice has no words")
  }

  private func assertLayout(at setting: String) {
    let parts = ["galleryMultiview", "liveNotice", "galleryHero", "sample-3"]
    let frames = parts.map { ($0, app.descendants(matching: .any)[$0].frame) }
    for (name, frame) in frames {
      XCTAssertFalse(frame.isEmpty, "\(name) has no frame at \(setting)")
      XCTAssertGreaterThanOrEqual(frame.minY, 59.5, "\(name) is above the safe area at \(setting)")
      XCTAssertLessThanOrEqual(frame.maxY, 1020.5, "\(name) is below the safe area at \(setting)")
      if name != "sample-3" {
        XCTAssertGreaterThanOrEqual(frame.minX, 79.5, "\(name) is left of the safe area at \(setting)")
        XCTAssertLessThanOrEqual(frame.maxX, 1840.5, "\(name) is right of the safe area at \(setting)")
      }
    }
    XCTAssertEqual(frames[0].1.minX, 80, accuracy: 2, "the buttons do not start at the left margin at \(setting)")
    XCTAssertEqual(frames[1].1.maxX, 1840, accuracy: 2, "the notice does not end at the right margin at \(setting)")
    for (index, first) in frames.enumerated() {
      for second in frames[(index + 1)...] {
        XCTAssertFalse(
          first.1.intersects(second.1), "\(first.0) \(first.1) overlaps \(second.0) \(second.1) at \(setting)"
        )
      }
    }
    XCTAssertLessThanOrEqual(frames[1].1.width, 790.5, "the notice is wider than its limit at \(setting)")
    XCTAssertGreaterThan(frames[2].1.height, 300, "the title is cut short at \(setting)")
  }
}
