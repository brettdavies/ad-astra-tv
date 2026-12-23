import XCTest

@MainActor
struct LaunchScreens {
  let app: XCUIApplication

  var gallery: XCUIElement { any("gallery") }
  var nextLaunch: XCUIElement { app.buttons["nextLaunchButton"] }
  var settingsButton: XCUIElement { app.buttons["settingsButton"] }
  var countdown: XCUIElement { any("countdown") }
  var goToGallery: XCUIElement { app.buttons["goToGallery"] }
  var clock: XCUIElement { any("countdownClock") }
  var detail: XCUIElement { any("countdownDetail") }
  var rest: XCUIElement { any("countdownRest") }
  var settings: XCUIElement { any("settings") }
  var watchLive: XCUIElement { app.buttons["watchLive"] }

  func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

  func eventually(upTo limit: TimeInterval, _ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(limit)
    while Date() < deadline {
      if condition() { return true }
      Thread.sleep(forTimeInterval: 0.25)
    }
    return condition()
  }

  func openGallery(scenario: String, arguments: [String] = ["-AATReset", "YES"]) async throws {
    try await DevServer.control(["scenario": scenario])
    app.launchArguments = arguments
    app.launch()
    XCTAssertTrue(gallery.waitForExistence(timeout: 15), "the Gallery did not appear")
    XCTAssertTrue(app.buttons["sample-1"].waitForExistence(timeout: 10), "the first still did not appear")
  }

  func moveFocusAcrossTheTopBand(to target: XCUIElement) -> Bool {
    XCUIRemote.shared.press(.up)
    for _ in 0 ..< 8 where !target.hasFocus {
      XCUIRemote.shared.press(.right)
      _ = eventually(upTo: 0.5) { target.hasFocus }
    }
    return target.hasFocus
  }

  func openCountdown(scenario: String = "nothing-live") async throws {
    try await openGallery(scenario: scenario)
    XCTAssertTrue(nextLaunch.waitForExistence(timeout: 15), "the next launch button is missing")
    XCTAssertTrue(moveFocusAcrossTheTopBand(to: nextLaunch), "focus did not reach the next launch button")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(countdown.waitForExistence(timeout: 10), "the countdown did not open")
  }

  func openSettings(scenario: String = "nothing-live", arguments: [String] = ["-AATReset", "YES"]) async throws {
    try await openGallery(scenario: scenario, arguments: arguments)
    XCTAssertTrue(settingsButton.waitForExistence(timeout: 10), "the Settings button is missing")
    XCTAssertTrue(moveFocusAcrossTheTopBand(to: settingsButton), "focus did not reach the Settings button")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(settings.waitForExistence(timeout: 10), "Settings did not open")
  }
}
