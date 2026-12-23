import XCTest

@MainActor
final class CountdownTests: XCTestCase {
  private let app = XCUIApplication()
  private var screens: LaunchScreens { LaunchScreens(app: app) }
  private var position: XCUIElement { app.otherElements["playerPosition"] }

  override func setUp() async throws {
    continueAfterFailure = false
    addTeardownBlock { try? await DevServer.control(["freeze": "off"]) }
  }

  func testTheCountdownShowsTheClockThePlannedTimeAndThePromise() async throws {
    try await screens.openCountdown()

    XCTAssertTrue(screens.clock.label.hasPrefix("Liftoff in"), "the clock reads \(screens.clock.label)")
    XCTAssertTrue(screens.detail.label.hasPrefix("Planned for "), "the line reads \(screens.detail.label)")
    XCTAssertTrue(screens.any("countdownName").exists)
    XCTAssertEqual(screens.any("countdownPromise").label, "The broadcast starts here automatically.")
    XCTAssertTrue(screens.goToGallery.hasFocus, "Go to Gallery does not have focus")
  }

  func testBackAndGoToGalleryReturnToTheNextLaunchButton() async throws {
    try await screens.openCountdown()

    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(screens.gallery.waitForExistence(timeout: 10), "Back did not return to the Gallery")
    XCTAssertTrue(screens.eventually(upTo: 5) { screens.nextLaunch.hasFocus }, "focus is not on the button")

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(screens.countdown.waitForExistence(timeout: 10))
    XCTAssertTrue(screens.goToGallery.hasFocus)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(screens.gallery.waitForExistence(timeout: 10), "Go to Gallery did not return")
    XCTAssertTrue(screens.eventually(upTo: 5) { screens.nextLaunch.hasFocus }, "focus is not on the button")
  }

  func testAHoldASlipAndACallOffChangeTheWords() async throws {
    try await screens.openCountdown()

    try await DevServer.control(["hold": "launch-2"])
    XCTAssertTrue(screens.eventually(upTo: 30) { screens.clock.label == "Countdown on hold" }, "no hold: \(screens.clock.label)")
    XCTAssertEqual(screens.detail.label, "A new time will show here.")

    try await DevServer.control(["slip": 120])
    XCTAssertTrue(screens.eventually(upTo: 30) { screens.clock.label.hasPrefix("Liftoff in") }, "the clock did not run again")
    XCTAssertTrue(screens.detail.label.contains(", moved from "), "the line reads \(screens.detail.label)")

    try await DevServer.control(["scrub": "launch-2"])
    XCTAssertTrue(screens.eventually(upTo: 30) { screens.clock.label == "Launch called off" }, "no call-off")
    XCTAssertEqual(screens.detail.label, "A new date will show here.")
    XCTAssertFalse(screens.any("countdownPromise").exists, "a called-off launch still promises a start")
  }

  func testWithAFrozenClockThePlannedTimeShowsWithinThirtyFiveSeconds() async throws {
    try await screens.openCountdown()
    XCTAssertTrue(screens.clock.label.hasPrefix("Liftoff in"))

    try await DevServer.control(["freeze": "on"])

    XCTAssertTrue(screens.eventually(upTo: 45) { !screens.clock.label.hasPrefix("Liftoff in") }, "the clock went on ticking")
    XCTAssertEqual(screens.detail.label, "Planned liftoff")
  }

  func testADateOnlyLaunchShowsTheDateAndNoPromise() async throws {
    try await screens.openCountdown(scenario: "day-only")

    XCTAssertEqual(screens.detail.label, "No time yet.")
    XCTAssertFalse(screens.any("countdownPromise").exists)
    XCTAssertFalse(screens.clock.label.hasPrefix("Liftoff in"))
  }

  func testItRestsAfterTwentySecondsAndTheFirstPressOnlyWakesIt() async throws {
    try await screens.openCountdown()

    XCTAssertTrue(screens.rest.waitForExistence(timeout: 30), "the screen did not rest")
    XCTAssertFalse(screens.goToGallery.exists, "the button is still on screen at rest")
    XCUIRemote.shared.press(.select)

    XCTAssertTrue(screens.goToGallery.waitForExistence(timeout: 5), "the press did not bring the picture back")
    XCTAssertTrue(screens.countdown.exists, "the waking press left the countdown")
    XCTAssertFalse(screens.gallery.exists)
  }

  func testBackWhileRestingGoesToTheGallery() async throws {
    try await screens.openCountdown()
    XCTAssertTrue(screens.rest.waitForExistence(timeout: 30), "the screen did not rest")

    XCUIRemote.shared.press(.menu)

    XCTAssertTrue(screens.gallery.waitForExistence(timeout: 10), "Back at rest did not return to the Gallery")
  }

  func testItsOwnBroadcastStartsOnItsOwn() async throws {
    try await screens.openCountdown()

    try await DevServer.control(["golive": "sample-2"])

    XCTAssertTrue(position.waitForExistence(timeout: 40), "the broadcast did not start")
    XCTAssertFalse(screens.countdown.exists)
  }

  func testAnotherBroadcastShowsTheNoticeAndTheCountdownGoesOn() async throws {
    try await screens.openCountdown()

    try await DevServer.control(["golive": "sample-3"])

    XCTAssertTrue(screens.watchLive.waitForExistence(timeout: 30), "the notice did not show")
    XCTAssertTrue(screens.countdown.exists, "the countdown closed")
    XCTAssertTrue(screens.goToGallery.hasFocus, "focus moved when something went live")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(screens.eventually(upTo: 5) { screens.watchLive.hasFocus }, "Up did not reach Watch Live")
    _ = screens.eventually(upTo: 1) { false }
    for _ in 0 ..< 3 where !screens.goToGallery.hasFocus {
      XCUIRemote.shared.press(.down)
      _ = screens.eventually(upTo: 1.5) { screens.goToGallery.hasFocus }
    }
    XCTAssertTrue(screens.goToGallery.hasFocus, "Down did not return; focused button \(focusedButtonID(in: app)): \(app.debugDescription)")

    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(position.waitForExistence(timeout: 40), "its own broadcast did not start after the other")
  }

  func testBackFromTheNoticeReturnsToTheGallery() async throws {
    try await screens.openCountdown()
    try await DevServer.control(["golive": "sample-3"])
    XCTAssertTrue(screens.watchLive.waitForExistence(timeout: 30), "the notice did not show")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(screens.eventually(upTo: 5) { screens.watchLive.hasFocus }, "Up did not reach Watch Live")

    XCUIRemote.shared.press(.menu)

    XCTAssertTrue(screens.gallery.waitForExistence(timeout: 10), "Back from the notice did not return to the Gallery")
  }

  func testAtRestAnotherBroadcastIsADimLine() async throws {
    try await screens.openCountdown()
    try await DevServer.control(["golive": "sample-3"])
    XCTAssertTrue(screens.rest.waitForExistence(timeout: 40), "the screen did not rest")

    XCTAssertTrue(screens.any("countdownLiveLine").waitForExistence(timeout: 10), "no line about the other broadcast")
    XCTAssertTrue(screens.any("countdownLiveLine").label.hasSuffix(" is live."))
    XCTAssertFalse(screens.watchLive.exists, "the notice is on screen at rest")
  }
}
