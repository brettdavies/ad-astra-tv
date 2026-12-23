import XCTest

@MainActor
final class TroubleTests: XCTestCase {
  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var tryAgain: XCUIElement { app.buttons["tryAgain"] }
  private var showAll: XCUIElement { app.buttons["showAll"] }
  private func filter(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  func testOfflineWithSavedStillsDimsThemAndOnlyTryAgainTakesFocus() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(app.buttons["sample-1"].waitForExistence(timeout: 20))
    try await Task.sleep(for: .seconds(4))
    app.terminate()
    app.launchArguments = ["-AATOffline", "YES"]
    app.launch()

    XCTAssertTrue(app.staticTexts["No Connection"].waitForExistence(timeout: 15), "no message")
    XCTAssertTrue(
      app.staticTexts["Videos will be ready to play when this Apple TV is back online."].exists, "wrong words"
    )
    XCTAssertTrue(eventually(5) { self.tryAgain.hasFocus }, "Try Again has no focus")
    let title = app.staticTexts["No Connection"].frame
    let words = app.staticTexts["Videos will be ready to play when this Apple TV is back online."].frame
    XCTAssertTrue(
      title.minY < words.minY && words.minY < tryAgain.frame.minY, "the message is not read before its button"
    )
    XCTAssertEqual(tryAgain.label, "Try Again")
    XCTAssertFalse(app.buttons["sample-1"].exists, "a dimmed still is reachable")
    XCTAssertFalse(filter("filterBroadcasts").exists, "a filter shows while offline")
    for press in [XCUIRemote.Button.down, .right, .left, .up] {
      XCUIRemote.shared.press(press)
      XCTAssertTrue(tryAgain.hasFocus, "focus left Try Again on \(press)")
    }
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(tryAgain.exists, "Try Again went away while still offline")
  }

  func testOfflineWithNothingSavedShowsTheMessageAloneWithTryAgainFocused() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launchArguments += ["-AATOffline", "YES"]
    app.launch()

    XCTAssertTrue(app.staticTexts["No Connection"].waitForExistence(timeout: 15), "no message")
    XCTAssertTrue(app.staticTexts["Videos will appear when this Apple TV is back online."].exists, "wrong words")
    XCTAssertTrue(eventually(5) { self.tryAgain.hasFocus }, "Try Again has no focus")
    XCTAssertFalse(gallery.exists)
  }

  func testAnEmptyLibraryWithBothFiltersOnSaysNothingYetAndFocusGoesToTheFilters() async throws {
    try await DevServer.control(["scenario": "empty"])
    app.launch()

    XCTAssertTrue(app.staticTexts["Nothing to show yet."].waitForExistence(timeout: 15), "no message")
    XCTAssertFalse(tryAgain.exists)
    XCTAssertFalse(showAll.exists)
    XCTAssertTrue(eventually(5) { self.filter("filterBroadcasts").hasFocus }, "focus is not on the filters")
  }

  func testBothFiltersOffNamesThemAndShowAllBringsTheStillsBack() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(app.buttons["sample-1"].waitForExistence(timeout: 20))

    XCUIRemote.shared.press(.up)
    XCTAssertTrue(eventually(5) { self.filter("filterBroadcasts").hasFocus })
    XCUIRemote.shared.press(.select)
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(eventually(5) { self.filter("filterVideos").hasFocus })
    XCUIRemote.shared.press(.select)

    XCTAssertTrue(app.staticTexts["Nothing to Show"].waitForExistence(timeout: 5), "no title")
    XCTAssertTrue(app.staticTexts["Broadcasts and Videos are both turned off."].exists, "no filter words")
    XCTAssertTrue(filter("filterVideos").hasFocus, "the notice took focus from the filter")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(eventually(5) { self.showAll.hasFocus }, "Down did not reach Show All")
    XCUIRemote.shared.press(.select)

    XCTAssertTrue(app.buttons["sample-1"].waitForExistence(timeout: 5), "the stills did not return")
    XCTAssertEqual(filter("filterBroadcasts").value as? String, "on")
    XCTAssertEqual(filter("filterVideos").value as? String, "on")
  }

  func testServerTroubleShowsTheMessageAndTheListComesBackOnItsOwnWhenTheServerReturns() async throws {
    executionTimeAllowance = 170
    try await DevServer.control(["scenario": "nothing-live"])
    try await DevServer.control(["down": "on"])
    app.launch()
    XCTAssertTrue(app.staticTexts["Videos aren't available right now."].waitForExistence(timeout: 20), "no message")
    XCTAssertTrue(eventually(5) { self.tryAgain.hasFocus }, "Try Again has no focus")

    try await DevServer.control(["down": "off"])

    XCTAssertTrue(gallery.waitForExistence(timeout: 60), "the list did not come back")
    XCTAssertTrue(app.buttons["sample-1"].exists)
  }

  func testAReturnAfterTenSecondsShowsTheListWithTheNoticeAndStartsNothing() async throws {
    executionTimeAllowance = 170
    try await DevServer.control(["scenario": "one-live"])
    try await DevServer.control(["down": "on"])
    app.launch()
    XCTAssertTrue(app.staticTexts["Videos aren't available right now."].waitForExistence(timeout: 20), "no message")
    try await Task.sleep(for: .seconds(12))

    try await DevServer.control(["down": "off"])

    XCTAssertTrue(gallery.waitForExistence(timeout: 60), "the list did not come back")
    XCTAssertTrue(app.buttons["watchLive"].waitForExistence(timeout: 10), "no notice")
    XCTAssertTrue(
      app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH 'Live now'")).firstMatch.exists,
      "the notice has no words"
    )
    XCTAssertFalse(position.exists, "a video started")
  }
}
