import XCTest

/// Two quick Backs on every page: the first leaves the page, and the second is a Back in the Gallery or nothing at all.
@MainActor
final class BackTwiceTests: XCTestCase, Polling {
  private struct Way {
    let press: XCUIRemote.Button
    let button: String
    let page: String
  }

  private let app = XCUIApplication()
  private let gaps: [TimeInterval] = [0, 0.1, 0.2, 0.4]
  private var inFront: Bool { app.state == .runningForeground }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

  private func settle(_ seconds: TimeInterval = 0.7) { _ = wait(upTo: seconds) { false } }

  /// The first still would leave the app on one Back, so every walk starts on the third.
  private func standOnTheThirdStill() {
    if !focusedButtonID(in: app).hasPrefix("sample-") { XCUIRemote.shared.press(.menu) }
    settle()
    for _ in 0 ..< 8 where !app.buttons["sample-1"].hasFocus { XCUIRemote.shared.press(.left) }
    for _ in 0 ..< 2 { XCUIRemote.shared.press(.right) }
    settle()
  }

  private func moveFocus(_ way: XCUIRemote.Button, to id: String) {
    XCUIRemote.shared.press(way)
    settle(0.5)
    for _ in 0 ..< 5 where !app.buttons[id].hasFocus {
      let isRight = app.buttons[id].frame.minX > app.buttons[focusedButtonID(in: app)].frame.minX
      XCUIRemote.shared.press(isRight ? .right : .left)
      settle(0.4)
    }
    XCTAssertTrue(app.buttons[id].hasFocus, "focus did not reach \(id)")
  }

  private func assertTwoBacksStay(on page: String, after gap: TimeInterval) {
    XCTAssertTrue(any(page).appears(within: 15), "\(page) did not open")
    settle(1.2)
    XCUIRemote.shared.press(.menu)
    Thread.sleep(forTimeInterval: gap)
    XCUIRemote.shared.press(.menu)
    settle(1.5)
    XCTAssertTrue(inFront, "two Backs \(gap) s apart on \(page) left the app")
    XCTAssertTrue(any("gallery").appears(within: 5), "two Backs \(gap) s apart on \(page) did not reach the Gallery")
  }

  func testTwoBacksFromEveryPageOfTheGalleryStayInTheApp() async throws {
    let ways = [
      "nothing-live": [
        Way(press: .up, button: "nextLaunchButton", page: "countdown"),
        Way(press: .up, button: "galleryMultiview", page: "multiview"),
        Way(press: .up, button: "gallerySearch", page: "searchScreen"),
        Way(press: .up, button: "settingsButton", page: "settings"),
        Way(press: .down, button: "allVideos", page: "allVideosScreen"),
      ],
      "landings": [
        Way(press: .down, button: "launchTogether", page: "togetherScreen"),
        Way(press: .down, button: "landTogether", page: "togetherScreen"),
      ],
    ]
    for (scenario, pages) in ways {
      app.launchArguments = ["-AATReset", "YES"]
      try await openTheGallery(app, scenario: scenario)
      for way in pages {
        XCTAssertTrue(app.buttons[way.button].appears(within: 15), "no \(way.button)")
        for gap in gaps {
          standOnTheThirdStill()
          moveFocus(way.press, to: way.button)
          XCUIRemote.shared.press(.select)
          assertTwoBacksStay(on: way.page, after: gap)
        }
      }
    }
  }

  func testTwoBacksFromAMissionStayInTheApp() async throws {
    try await openTheGallery(app, scenario: "nothing-live")
    for gap in gaps {
      standOnTheThirdStill()
      XCUIRemote.shared.press(.select)
      assertTwoBacksStay(on: "mission", after: gap)
    }
  }

  /// The Back that follows the Gallery's appearance, on the way that once left the app: a video opened from Search.
  func testABackRightAfterTheGalleryAppearsReachesTheFirstStill() async throws {
    for step in 0 ... 8 {
      try await openTheGallery(app, scenario: "nothing-live")
      standOnTheThirdStill()
      moveFocus(.up, to: "gallerySearch")
      XCUIRemote.shared.press(.select)
      XCTAssertTrue(any("searchScreen").appears(within: 15), "Search did not open")
      settle()
      app.typeText("sample")
      playTheFirstResult()
      settle(8)
      app.dismissTheOffer()
      pressBackUntil(any("searchScreen"), in: app)
      assertTheNextBackReachesTheFirstStill(after: Double(step) * 0.025)
    }
  }

  func testABackRightAfterALinkedCountdownReachesTheFirstStill() async throws {
    try await openTheGallery(app, scenario: "nothing-live")
    app.terminate()
    try app.open(XCTUnwrap(URL(string: "adastratv://countdown/launch-2")))
    XCTAssertTrue(any("countdown").appears(within: 15), "the countdown did not open")
    settle(1.5)
    assertTheNextBackReachesTheFirstStill(after: 0)
  }

  private func playTheFirstResult() {
    let result = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'sample-' AND hasFocus == true")).firstMatch
    for press in Array(repeating: [XCUIRemote.Button.down, .right], count: 12).flatMap(\.self) where !result.exists {
      XCUIRemote.shared.press(press)
      settle(0.4)
    }
    XCUIRemote.shared.press(.playPause)
    XCTAssertTrue(any("playerPosition").appears(within: 15), "the video did not open")
  }

  /// Short presses, because the length of one is the least time between two.
  private func assertTheNextBackReachesTheFirstStill(after gap: TimeInterval) {
    XCUIRemote.shared.press(.menu, forDuration: 0.01)
    if gap > 0 { Thread.sleep(forTimeInterval: gap) }
    XCUIRemote.shared.press(.menu, forDuration: 0.01)
    settle(1.5)
    let stayed = inFront
    if !stayed { app.activate() }
    settle(0.7)
    print("BACK gap \(gap) reached the Gallery after \(app.readoutField("shellState", "back")) ms, stayed \(stayed)")
    XCTAssertTrue(stayed, "a Back \(gap) s after the one to the Gallery left the app")
    if stayed { XCTAssertTrue(app.buttons["sample-1"].hasFocus, "focus is on \(focusedButtonID(in: app))") }
  }
}
