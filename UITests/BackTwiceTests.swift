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
  private let gaps: [TimeInterval] = [0, 0.2]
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
    _ = wait(upTo: 0.7) { app.buttons["sample-1"].hasFocus }
    for _ in 0 ..< 8 where !app.buttons["sample-1"].hasFocus { XCUIRemote.shared.press(.left) }
    for _ in 0 ..< 2 { XCUIRemote.shared.press(.right) }
    settle()
  }

  private func moveFocus(_ way: XCUIRemote.Button, to id: String) {
    XCUIRemote.shared.press(way)
    _ = wait(upTo: 0.5) { app.buttons[id].hasFocus }
    for _ in 0 ..< 5 where !app.buttons[id].hasFocus {
      let isRight = app.buttons[id].frame.minX > app.buttons[focusedButtonID(in: app)].frame.minX
      XCUIRemote.shared.press(isRight ? .right : .left)
      _ = wait(upTo: 0.4) { app.buttons[id].hasFocus }
    }
    XCTAssertTrue(app.buttons[id].hasFocus, "focus did not reach \(id)")
  }

  /// `isDeep`: the page lies over another one, or its first Back can hide the player's bar.
  private func assertTwoBacksStay(on page: String, after gap: TimeInterval, isDeep: Bool = false) {
    XCTAssertTrue(any(page).appears(within: 15), "\(page) did not open")
    settle(1.2)
    XCUIRemote.shared.press(.menu)
    Thread.sleep(forTimeInterval: gap)
    XCUIRemote.shared.press(.menu)
    settle(1.5)
    XCTAssertTrue(inFront, "two Backs \(gap) s apart on \(page) left the app")
    if isDeep { pressBackUntil(any("gallery"), in: app) }
    XCTAssertTrue(any("gallery").appears(within: 5), "two Backs \(gap) s apart on \(page) did not reach the Gallery")
  }

  func testTwoBacksFromEveryPageOfTheGalleryStayInTheApp() async throws {
    try await assertTwoBacksStay(in: "nothing-live", from: [
      Way(press: .up, button: "nextLaunchButton", page: "countdown"),
      Way(press: .up, button: "galleryMultiview", page: "multiview"),
      Way(press: .up, button: "gallerySearch", page: "searchScreen"),
      Way(press: .up, button: "settingsButton", page: "settings"),
      Way(press: .down, button: "allVideos", page: "allVideosScreen"),
    ])
  }

  func testTwoBacksFromTheTogetherPagesStayInTheApp() async throws {
    try await assertTwoBacksStay(in: "landings", from: [
      Way(press: .down, button: "launchTogether", page: "togetherScreen"),
      Way(press: .down, button: "landTogether", page: "togetherScreen"),
    ])
  }

  private func assertTwoBacksStay(in scenario: String, from pages: [Way]) async throws {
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

  func testTwoBacksFromAPageOverAnotherStayInTheApp() async throws {
    try await openTheGallery(app, scenario: "nothing-live")
    for gap in gaps {
      standOnTheThirdStill()
      moveFocus(.up, to: "settingsButton")
      XCUIRemote.shared.press(.select)
      settle(1.5)
      for _ in 0 ..< 2 {
        XCUIRemote.shared.press(.down)
        settle(0.5)
      }
      XCUIRemote.shared.press(.select)
      assertTwoBacksStay(on: "helpPage", after: gap, isDeep: true)

      standOnTheThirdStill()
      XCUIRemote.shared.press(.select)
      XCTAssertTrue(any("mission").appears(within: 15), "the page did not open")
      settle()
      XCUIRemote.shared.press(.select)
      assertTwoBacksStay(on: "playerPosition", after: gap, isDeep: true)
    }
  }

  /// A Back on the first still leaves the app, so focus must never stop there on its way to the button that opened the
  /// page. Slow frames let the second Back land that early.
  func testABackRightAfterThePageClosesReachesTheFirstStill() async throws {
    app.launchArguments += ["-AATSlowFrames", "0.1"]
    try await openTheGallery(app, scenario: "nothing-live")
    for button in ["gallerySearch", "nextLaunchButton", "settingsButton"] {
      for _ in 0 ..< 2 {
        moveFocus(.up, to: button)
        XCUIRemote.shared.press(.select)
        XCTAssertTrue(any("gallery").vanishes(within: 15), "\(button) did not open its page")
        settle(1.5)
        assertTwoBacksReachTheFirstStill(from: "the page of \(button)")
      }
    }
  }

  /// Here the Gallery has never had focus.
  func testABackRightAfterALinkedCountdownReachesTheFirstStill() async throws {
    app.launchArguments += ["-AATSlowFrames", "0.1"]
    try await openTheGallery(app, scenario: "nothing-live")
    app.terminate()
    try app.open(XCTUnwrap(URL(string: "adastratv://countdown/launch-2")))
    XCTAssertTrue(any("countdown").appears(within: 15), "the countdown did not open")
    settle(1.5)
    assertTwoBacksReachTheFirstStill(from: "a linked countdown")
  }

  /// Focus tells whether the app is still there: its state goes on saying so for seconds after it has left.
  private func assertTwoBacksReachTheFirstStill(from page: String) {
    for _ in 0 ..< 2 { XCUIRemote.shared.press(.menu, forDuration: 0.01) }
    settle(2)
    XCTAssertTrue(app.buttons["sample-1"].hasFocus, "two Backs on \(page) left the app or stopped short of the first still")
  }
}
