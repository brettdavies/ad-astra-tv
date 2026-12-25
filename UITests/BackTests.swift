import XCTest

@MainActor
final class BackTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var bar: XCUIElement { app.otherElements["Media Controls"] }
  // Apple's own accessibility identifier for the Info tab's content.
  private var panel: XCUIElement { app.otherElements["AVInfoPanelDescriptionView"] }
  private var coverButton: XCUIElement { app.buttons["coverButton"] }
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var recordingRow: XCUIElement { app.buttons["sample-3"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func launchAndSettle(
    coverAt: Int? = nil, coverWhen: String = "hidden", actionsAt: Int? = nil
  ) async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    if let coverAt {
      app.launchEnvironment["COVER_AT"] = String(coverAt)
      app.launchEnvironment["COVER_WHEN"] = coverWhen
    }
    if let actionsAt { app.launchEnvironment["ACTIONS_AT"] = String(actionsAt) }
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15), "no list")
    app.open(URL(string: "adastratv://play/sample-3")!)
    XCTAssertTrue(position.appears(within: 15), "no player position element")
    XCTAssertTrue(wait(until: { seconds() >= 3 && !bar.exists }, upTo: 20), "transport bar did not hide")
    // Back would also dismiss the test's own actions, which this test needs to see.
    if actionsAt == nil { app.dismissTheOffer() }
  }

  private func assertLeftThePlayer(_ message: String) {
    XCTAssertTrue(gallery.appears(within: 5), "\(message): the list did not appear")
    XCTAssertTrue(position.vanishes(within: 3), "\(message): the player is still on screen")
    XCTAssertTrue(wait(until: { recordingRow.hasFocus }, upTo: 3), "\(message): focus is not on the video")
    XCTAssertTrue(wait(until: { openPlayers() == 0 }, upTo: 5), "\(message): a player is still open")
  }

  func testBackWithBarHiddenLeavesThePlayer() async throws {
    try await launchAndSettle()
    XCTAssertFalse(bar.exists)
    pressBack(case: "bar hidden", press: 1)
    assertLeftThePlayer("Back did not leave the player")
    XCTAssertFalse(bar.exists)
  }

  func testBackWithBarVisibleHidesItBeforeReachingTheHandler() async throws {
    try await launchAndSettle()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(bar.appears(within: 5), "transport bar missing after Select")
    pressBack(case: "bar visible, paused", press: 1)
    XCTAssertTrue(bar.vanishes(within: 3), "first Back left the bar up")
    XCTAssertEqual(leaves(), 0, "first Back left the player")
    pressBack(case: "bar visible, paused", press: 2)
    assertLeftThePlayer("second Back did not leave the player")
  }

  func testBackWithBarVisibleWhilePlayingHidesItBeforeReachingTheHandler() async throws {
    try await launchAndSettle()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(bar.appears(within: 5), "transport bar missing after Select")
    app.waitForFocus()
    XCUIRemote.shared.press(.select)
    let resumed = seconds()
    XCTAssertTrue(wait(until: { seconds() > resumed + 0.5 }, upTo: 3), "video did not resume")
    XCTAssertTrue(bar.exists, "transport bar hid before Back")
    pressBack(case: "bar visible, playing", press: 1)
    XCTAssertTrue(bar.vanishes(within: 3), "first Back left the bar up")
    XCTAssertEqual(leaves(), 0, "first Back left the player")
    pressBack(case: "bar visible, playing", press: 2)
    assertLeftThePlayer("second Back did not leave the player")
  }

  func testLeavingFromTheInfoPanelTakesThreeBacks() async throws {
    try await launchAndSettle()
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(panel.appears(within: 5), "panel did not open")
    app.waitForFocusInPanel()
    pressBack(case: "panel open", press: 1)
    XCTAssertTrue(panel.vanishes(within: 3), "first Back left the panel open")
    XCTAssertEqual(leaves(), 0, "first Back left the player")
    XCTAssertTrue(bar.exists, "closing the panel did not bring back the transport bar")
    pressBack(case: "panel open", press: 2)
    XCTAssertTrue(bar.vanishes(within: 3), "second Back left the bar up")
    XCTAssertEqual(leaves(), 0, "second Back left the player")
    pressBack(case: "panel open", press: 3)
    assertLeftThePlayer("third Back did not leave the player")
  }

  func testCoverTakesFocusAndBackLeavesThePlayerWithTheBarHidden() async throws {
    try await launchAndSettle(coverAt: 9)
    XCTAssertTrue(coverButton.appears(within: 15), "cover did not appear")
    XCTAssertTrue(wait(until: { coverButton.hasFocus }, upTo: 3), "cover button has no focus")
    let shown = seconds()
    XCTAssertTrue(wait(until: { seconds() >= shown + 2 }, upTo: 6), "the player stopped ticking")
    XCTAssertTrue(coverButton.hasFocus, "cover button lost focus across ticks")
    XCTAssertEqual(leaves(), 0)
    pressBack(case: "cover, bar hidden", press: 1)
    assertLeftThePlayer("Back did not leave the player")
  }

  func testCoverTakesFocusAndBackLeavesThePlayerWithTheBarShowing() async throws {
    try await launchAndSettle(coverAt: 9, coverWhen: "bar")
    XCTAssertFalse(coverButton.exists, "cover appeared with the bar hidden")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(bar.appears(within: 5), "transport bar missing after Select")
    app.waitForFocus()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(coverButton.appears(within: 10), "cover did not appear")
    XCTAssertTrue(wait(until: { coverButton.hasFocus }, upTo: 3), "cover button has no focus")
    let shown = seconds()
    XCTAssertTrue(wait(until: { seconds() >= shown + 2 }, upTo: 6), "the player stopped ticking")
    XCTAssertTrue(coverButton.hasFocus, "cover button lost focus across ticks")
    XCTAssertEqual(leaves(), 0)
    pressBack(case: "cover, bar showing", press: 1)
    assertLeftThePlayer("Back did not leave the player")
  }

  func testBackAfterACoverShownOverTheBarGoesAwayFollowsTheBarTheSystemBringsBack() async throws {
    try await launchAndSettle(coverAt: 9, coverWhen: "bar")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(bar.appears(within: 5), "transport bar missing after Select")
    app.waitForFocus()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(coverButton.appears(within: 10), "cover did not appear")
    XCTAssertTrue(wait(until: { coverButton.hasFocus }, upTo: 3), "cover button has no focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(coverButton.vanishes(within: 5), "cover did not go away")
    XCTAssertTrue(bar.appears(within: 3), "the system did not bring the bar back")
    XCTAssertTrue(wait(until: { barFlag() == 1 }, upTo: 3), "the model does not know the bar is showing")
    XCTAssertEqual(leaves(), 0)
    pressBack(case: "cover gone, bar back", press: 1)
    XCTAssertTrue(bar.vanishes(within: 3), "first Back left the bar up")
    XCTAssertEqual(leaves(), 0, "first Back left the player")
    XCTAssertTrue(wait(until: { barFlag() == 0 }, upTo: 3), "the model still thinks the bar is up")
    pressBack(case: "cover gone, bar back", press: 2)
    assertLeftThePlayer("second Back did not leave the player")
  }

  func testBackWithActionsShowingRemovesThemBeforeTheNextBackLeaves() async throws {
    try await launchAndSettle(actionsAt: 9)
    XCTAssertTrue(wait(until: { actionCount() == 1 }, upTo: 15), "actions did not appear")
    XCTAssertEqual(leaves(), 0)
    pressBack(case: "actions showing", press: 1)
    XCTAssertTrue(wait(until: { actionCount() == 0 }, upTo: 3), "first Back left the actions up")
    XCTAssertEqual(leaves(), 0, "first Back left the player")
    pressBack(case: "actions showing", press: 2)
    assertLeftThePlayer("second Back did not leave the player")
  }

  private func pressBack(case name: String, press: Int) {
    let before = (leaves(), bar.exists, panel.exists, controlsText())
    XCTAssertEqual(before.0, 0, "an earlier Back reached the handler")
    if !panel.exists { app.waitForFocus() }
    XCUIRemote.shared.press(.menu)
    _ = wait(until: { (leaves(), bar.exists, panel.exists, controlsText()) != before }, upTo: 3)
    let after = (leaves(), bar.exists, panel.exists, controlsText())
    print(
      "BACKRESULT \(name) press=\(press) handler \(before.0)->\(after.0) bar \(before.1)->\(after.1)"
        + " panel \(before.2)->\(after.2)"
    )
    let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    screenshot.name = "\(name) press \(press)"
    screenshot.lifetime = .keepAlways
    add(screenshot)
  }

  private func seconds() -> Double {
    Double(position.value as? String ?? "") ?? 0
  }

  private func openPlayers() -> Int {
    let value = app.otherElements["shellState"].value as? String ?? ""
    let field = value.split(separator: " ").first { $0.hasPrefix("players=") }
    return Int(field?.dropFirst("players=".count) ?? "") ?? -1
  }

  private func controlsText() -> String {
    let readout = app.otherElements["controlsState"]
    return readout.exists ? readout.value as? String ?? "" : ""
  }

  private func leaves() -> Int {
    guard app.otherElements["controlsState"].exists else { return -1 }
    let value = app.otherElements["controlsState"].value as? String ?? ""
    let field = value.split(separator: " ").first { $0.hasPrefix("leaves=") }
    return Int(field?.dropFirst("leaves=".count) ?? "") ?? -1
  }

  private func actionCount() -> Int {
    let value = app.otherElements["controlsState"].value as? String ?? ""
    let field = value.split(separator: " ").first { $0.hasPrefix("actions=") }
    return Int(field?.dropFirst("actions=".count) ?? "") ?? -1
  }

  private func barFlag() -> Int {
    let value = app.otherElements["controlsState"].value as? String ?? ""
    let field = value.split(separator: " ").first { $0.hasPrefix("bar=") }
    return Int(field?.dropFirst("bar=".count) ?? "") ?? -1
  }
}
