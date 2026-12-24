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

  private func assertCentered(_ elements: [XCUIElement], _ what: String) {
    let frames = elements.map(\.frame)
    let block = frames.dropFirst().reduce(frames[0]) { $0.union($1) }
    XCTAssertEqual(block.midX, 960, accuracy: 3, "\(what) is not centered across: \(block)")
    XCTAssertEqual(block.midY, 540, accuracy: 3, "\(what) is not centered down: \(block)")
  }

  private func assertInsideTheSafeArea(_ elements: [XCUIElement], _ what: String) {
    for frame in elements.map(\.frame) {
      XCTAssertGreaterThanOrEqual(frame.minX, 79.5, "\(what) leaves the safe area: \(frame)")
      XCTAssertLessThanOrEqual(frame.maxX, 1840.5, "\(what) leaves the safe area: \(frame)")
      XCTAssertGreaterThanOrEqual(frame.minY, 59.5, "\(what) leaves the safe area: \(frame)")
      XCTAssertLessThanOrEqual(frame.maxY, 1020.5, "\(what) leaves the safe area: \(frame)")
    }
  }

  private func shoot(_ name: String) {
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = name
    shot.lifetime = .keepAlways
    add(shot)
  }

  func testOfflineWithSavedStillsDimsThemAndOnlyTryAgainTakesFocus() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 20))
    try await Task.sleep(for: .seconds(4))
    app.terminate()
    app.launchArguments = ["-AATOffline", "YES"]
    app.launch()

    XCTAssertTrue(app.staticTexts["No Connection"].appears(within: 15), "no message")
    XCTAssertTrue(
      app.staticTexts["Videos will be ready to play when this Apple TV is back online."].exists, "wrong words"
    )
    XCTAssertTrue(eventually(5) { self.tryAgain.hasFocus }, "Try Again has no focus")
    let title = app.staticTexts["No Connection"].frame
    XCTAssertEqual(title.minX, 80, accuracy: 1, "the message over saved stills is not at the left")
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

    XCTAssertTrue(app.staticTexts["No Connection"].appears(within: 15), "no message")
    XCTAssertTrue(app.staticTexts["Videos will appear when this Apple TV is back online."].exists, "wrong words")
    XCTAssertTrue(eventually(5) { self.tryAgain.hasFocus }, "Try Again has no focus")
    XCTAssertFalse(gallery.exists)
    assertCentered(noConnectionBlock(), "No Connection")
  }

  func testAnEmptyLibraryWithBothFiltersOnSaysNothingYetAndFocusGoesToTheFilters() async throws {
    try await DevServer.control(["scenario": "empty"])
    app.launch()

    XCTAssertTrue(app.staticTexts["Nothing to show yet."].appears(within: 15), "no message")
    XCTAssertFalse(tryAgain.exists)
    XCTAssertFalse(showAll.exists)
    XCTAssertTrue(eventually(5) { self.filter("filterBroadcasts").hasFocus }, "focus is not on the filters")
    assertCentered([app.staticTexts["Nothing to show yet."]], "Nothing to show yet.")
  }

  func testBothFiltersOffNamesThemAndShowAllBringsTheStillsBack() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launchArguments += ["-AATShowsVideos", "YES"]
    app.launch()
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 20))

    XCUIRemote.shared.press(.up)
    XCTAssertTrue(eventually(5) { self.filter("filterBroadcasts").hasFocus })
    XCUIRemote.shared.press(.select)
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(eventually(5) { self.filter("filterVideos").hasFocus })
    XCUIRemote.shared.press(.select)

    XCTAssertTrue(app.staticTexts["Nothing to Show"].appears(within: 5), "no title")
    XCTAssertEqual(app.staticTexts["Nothing to Show"].frame.minX, 80, accuracy: 1, "the title is not at the left")
    XCTAssertTrue(app.staticTexts["Broadcasts and Videos are both turned off."].exists, "no filter words")
    XCTAssertTrue(filter("filterVideos").hasFocus, "the notice took focus from the filter")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(eventually(5) { self.showAll.hasFocus }, "Down did not reach Show All")
    XCUIRemote.shared.press(.select)

    XCTAssertTrue(app.buttons["sample-1"].appears(within: 5), "the stills did not return")
    XCTAssertEqual(filter("filterBroadcasts").value as? String, "on")
    XCTAssertEqual(filter("filterVideos").value as? String, "on")
  }

  func testServerTroubleShowsTheMessageAndTheListComesBackOnItsOwnWhenTheServerReturns() async throws {
    executionTimeAllowance = 170
    try await DevServer.control(["scenario": "nothing-live"])
    try await DevServer.control(["down": "on"])
    app.launch()
    XCTAssertTrue(app.staticTexts["Videos aren't available right now."].appears(within: 20), "no message")
    XCTAssertTrue(eventually(5) { self.tryAgain.hasFocus }, "Try Again has no focus")
    assertCentered([app.staticTexts["Videos aren't available right now."], tryAgain], "the server message")

    try await DevServer.control(["down": "off"])

    XCTAssertTrue(gallery.appears(within: 60), "the list did not come back")
    XCTAssertTrue(app.buttons["sample-1"].exists)
  }

  func testAReturnAfterTenSecondsShowsTheListWithTheNoticeAndStartsNothing() async throws {
    executionTimeAllowance = 170
    try await DevServer.control(["scenario": "one-live"])
    try await DevServer.control(["down": "on"])
    app.launch()
    XCTAssertTrue(app.staticTexts["Videos aren't available right now."].appears(within: 20), "no message")
    try await Task.sleep(for: .seconds(12))

    try await DevServer.control(["down": "off"])

    XCTAssertTrue(gallery.appears(within: 60), "the list did not come back")
    XCTAssertTrue(app.buttons["watchLive"].appears(within: 10), "no notice")
    XCTAssertTrue(
      app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH 'Live now'")).firstMatch.exists,
      "the notice has no words"
    )
    XCTAssertFalse(position.exists, "a video started")
  }

  private func noConnectionBlock() -> [XCUIElement] {
    [
      app.staticTexts["No Connection"], app.staticTexts["Videos will appear when this Apple TV is back online."],
      tryAgain,
    ]
  }

  func testTheCenteredMessagesStayCenteredAndInsideTheSafeAreaAtTheLargestText() async throws {
    executionTimeAllowance = 170
    let largest = ["-AATReset", "YES", "-AATTextSize", "largest"]

    try await DevServer.control(["scenario": "nothing-live"])
    app.launchArguments = largest + ["-AATOffline", "YES"]
    app.launch()
    XCTAssertTrue(app.staticTexts["No Connection"].appears(within: 15), "no connection message")
    XCTAssertTrue(eventually(5) { self.tryAgain.hasFocus }, "Try Again has no focus")
    assertCentered(noConnectionBlock(), "No Connection at the largest text")
    assertInsideTheSafeArea(noConnectionBlock(), "No Connection at the largest text")
    shoot("trouble-largest-no-connection")
    app.terminate()

    try await DevServer.control(["scenario": "empty"])
    app.launchArguments = largest
    app.launch()
    let nothing = app.staticTexts["Nothing to show yet."]
    XCTAssertTrue(nothing.appears(within: 15), "no empty message")
    assertCentered([nothing], "Nothing to show yet. at the largest text")
    assertInsideTheSafeArea([nothing], "Nothing to show yet. at the largest text")
    shoot("trouble-largest-nothing-yet")
    app.terminate()

    try await DevServer.control(["scenario": "nothing-live"])
    try await DevServer.control(["down": "on"])
    app.launch()
    let trouble = [app.staticTexts["Videos aren't available right now."], tryAgain]
    XCTAssertTrue(trouble[0].appears(within: 20), "no server message")
    XCTAssertTrue(eventually(5) { self.tryAgain.hasFocus }, "Try Again has no focus")
    assertCentered(trouble, "the server message at the largest text")
    assertInsideTheSafeArea(trouble, "the server message at the largest text")
    shoot("trouble-largest-server")
    try await DevServer.control(["down": "off"])
  }
}
