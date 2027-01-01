import XCTest

@MainActor
final class CountdownTests: XCTestCase {
  private let app = XCUIApplication()
  private var screens: LaunchScreens { LaunchScreens(app: app) }

  override func setUp() async throws {
    continueAfterFailure = false
  }

  private func moveFocus(_ button: XCUIRemote.Button, to target: XCUIElement) -> Bool {
    for _ in 0 ..< 3 where !target.hasFocus {
      XCUIRemote.shared.press(button)
      _ = screens.eventually(upTo: 1.5) { target.hasFocus }
    }
    return target.hasFocus
  }

  /// A Down sent within a second of arriving on Watch Live is dropped, and focus reports no sign that it is ready.
  private func focusHolds(on target: XCUIElement, for span: TimeInterval) -> Bool {
    var since: Date?
    return screens.eventually(upTo: span + 4) {
      guard target.hasFocus else {
        since = nil
        return false
      }
      let start = since ?? Date()
      since = start
      return Date().timeIntervalSince(start) >= span
    }
  }

  /// Focus grows the button with an animation, so a frame can still be settling by a fraction of a point.
  private func assertInPlace(_ old: CGRect, _ message: String, line: UInt = #line) {
    let new = screens.goToGallery.frame
    XCTAssertEqual(new.minX, old.minX, accuracy: 1, message, line: line)
    XCTAssertEqual(new.minY, old.minY, accuracy: 1, message, line: line)
  }

  func testTheCountdownShowsTheClockThePlannedTimeAndThePromiseThenAHoldASlipAndACallOffChangeTheWords() async throws {
    try await screens.openCountdown()

    XCTAssertTrue(screens.clock.label.hasPrefix("Liftoff in"), "the clock reads \(screens.clock.label)")
    XCTAssertTrue(screens.detail.label.hasPrefix("Planned for "), "the line reads \(screens.detail.label)")
    XCTAssertEqual(screens.any("countdownName").frame.minX, 80, accuracy: 1, "the name is not at the left margin")
    XCTAssertEqual(screens.any("countdownPromise").label, "The livestream starts here automatically.")
    // The button still grows into focus when it first reports it.
    XCTAssertTrue(focusHolds(on: screens.goToGallery, for: 1), "Go to Gallery does not have focus")
    let button = screens.goToGallery.frame
    XCTAssertTrue(screens.any("countdownCredit").appears(within: 10), "no credit")
    XCTAssertEqual(screens.any("countdownCredit").frame.maxY, 1020, accuracy: 1, "the credit is not at the bottom")

    try await DevServer.control(["hold": "launch-2"])
    XCTAssertTrue(screens.eventually(upTo: 30) { screens.clock.label == "Countdown on hold" }, "no hold: \(screens.clock.label)")
    assertInPlace(button, "the hold moved the button")
    XCTAssertEqual(screens.detail.label, "A new time will show here.")

    try await DevServer.control(["slip": 120])
    XCTAssertTrue(screens.eventually(upTo: 30) { screens.clock.label.hasPrefix("Liftoff in") }, "the clock did not run again")
    XCTAssertTrue(screens.detail.label.contains(", moved from "), "the line reads \(screens.detail.label)")

    try await DevServer.control(["scrub": "launch-2"])
    XCTAssertTrue(screens.eventually(upTo: 30) { screens.clock.label == "Launch called off" }, "no call-off")
    assertInPlace(button, "the call-off moved the button")
    XCTAssertEqual(screens.detail.label, "A new date will show here.")
    XCTAssertFalse(screens.any("countdownPromise").exists, "a called-off launch still promises a start")
  }

  func testBackAndGoToGalleryReturnToTheNextLaunchButtonAndAnotherBroadcastShowsTheNotice() async throws {
    try await screens.openCountdown()

    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(screens.gallery.appears(within: 10), "Back did not return to the Gallery")
    XCTAssertTrue(screens.eventually(upTo: 5) { screens.nextLaunch.hasFocus }, "focus is not on the button")

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(screens.countdown.appears(within: 10))
    XCTAssertTrue(screens.goToGallery.hasFocus)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(screens.gallery.appears(within: 10), "Go to Gallery did not return")
    XCTAssertTrue(screens.eventually(upTo: 5) { screens.nextLaunch.hasFocus }, "focus is not on the button")

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(screens.countdown.appears(within: 10))
    try await DevServer.control(["golive": "sample-3"])
    XCTAssertTrue(screens.watchLive.appears(within: 30), "the notice did not show")
    XCTAssertTrue(screens.countdown.exists, "the countdown closed")
    XCTAssertTrue(screens.goToGallery.hasFocus, "focus moved when something went live")
    XCTAssertTrue(moveFocus(.up, to: screens.watchLive), "Up did not reach Watch Live")
    XCTAssertTrue(focusHolds(on: screens.watchLive, for: 1), "Watch Live did not keep focus for a second")
    XCTAssertTrue(moveFocus(.down, to: screens.goToGallery), "Down did not return; focused \(app.focusedButtonLabels())")
    XCTAssertTrue(moveFocus(.up, to: screens.watchLive), "Up did not reach Watch Live again")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(screens.countdown.vanishes(within: 15), "the livestream did not open")
    pressBackUntil(screens.countdown, in: app)
    XCTAssertTrue(
      screens.eventually(upTo: 5) { screens.goToGallery.hasFocus }, "Back left focus on \(app.focusedButtonLabels())"
    )
    XCTAssertTrue(moveFocus(.up, to: screens.watchLive), "Up did not reach Watch Live after the livestream")

    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(screens.gallery.appears(within: 10), "Back from the notice did not return to the Gallery")
  }

  func testBackFromALivestreamThatBeganOnTheCountdownShowsTheLiveStill() async throws {
    try await screens.openCountdown()
    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(screens.countdown.vanishes(within: 30), "the livestream did not open")
    XCTAssertTrue(app.otherElements["playerPosition"].appears(within: 20), "the livestream did not play")
    pressBackUntilTheGallery(in: app)
    XCTAssertTrue(screens.gallery.appears(within: 10), "Back did not reach the Gallery")
    let live = app.buttons["sample-2"]
    XCTAssertTrue(screens.eventually(upTo: 5) { live.exists && live.frame.minX >= 0 }, "the live still is at \(live.frame.minX)")
  }
}
