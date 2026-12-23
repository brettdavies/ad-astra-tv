import XCTest

@MainActor
final class BackTests: XCTestCase {
  private let app = XCUIApplication()
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var bar: XCUIElement { app.otherElements["Media Controls"] }
  // Apple's own accessibility identifier for the Info tab's content.
  private var panel: XCUIElement { app.otherElements["AVInfoPanelDescriptionView"] }
  private var coverButton: XCUIElement { app.buttons["coverButton"] }

  override func setUp() {
    continueAfterFailure = false
  }

  private func launchAndSettle(coverAt: Int? = nil, coverWhen: String = "hidden", actionsAt: Int? = nil) {
    if let coverAt {
      app.launchEnvironment["COVER_AT"] = String(coverAt)
      app.launchEnvironment["COVER_WHEN"] = coverWhen
    }
    if let actionsAt { app.launchEnvironment["ACTIONS_AT"] = String(actionsAt) }
    app.launch()
    XCTAssertTrue(position.waitForExistence(timeout: 15), "no player position element")
    XCTAssertTrue(wait(until: { seconds() >= 3 && !bar.exists }, upTo: 20), "transport bar did not hide")
  }

  func testBackWithBarHiddenReachesTheHandler() {
    launchAndSettle()
    XCTAssertFalse(bar.exists)
    pressBack(case: "bar hidden", press: 1)
    XCTAssertTrue(wait(until: { leaves() == 1 }, upTo: 3), "the handler did not run")
    XCTAssertFalse(bar.exists)
  }

  func testBackWithBarVisibleHidesItBeforeReachingTheHandler() {
    launchAndSettle()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(bar.waitForExistence(timeout: 5), "transport bar missing after Select")
    pressBack(case: "bar visible, paused", press: 1)
    XCTAssertTrue(bar.waitForNonExistence(timeout: 3), "first Back left the bar up")
    XCTAssertEqual(leaves(), 0, "first Back reached the handler")
    pressBack(case: "bar visible, paused", press: 2)
    XCTAssertTrue(wait(until: { leaves() == 1 }, upTo: 3), "second Back did not reach the handler")
  }

  func testBackWithBarVisibleWhilePlayingHidesItBeforeReachingTheHandler() {
    launchAndSettle()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(bar.waitForExistence(timeout: 5), "transport bar missing after Select")
    XCUIRemote.shared.press(.select)
    let resumed = seconds()
    XCTAssertTrue(wait(until: { seconds() > resumed + 0.5 }, upTo: 3), "video did not resume")
    XCTAssertTrue(bar.exists, "transport bar hid before Back")
    pressBack(case: "bar visible, playing", press: 1)
    XCTAssertTrue(bar.waitForNonExistence(timeout: 3), "first Back left the bar up")
    XCTAssertEqual(leaves(), 0, "first Back reached the handler")
    pressBack(case: "bar visible, playing", press: 2)
    XCTAssertTrue(wait(until: { leaves() == 1 }, upTo: 3), "second Back did not reach the handler")
  }

  func testLeavingFromTheInfoPanelTakesThreeBacks() {
    launchAndSettle()
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(panel.waitForExistence(timeout: 5), "panel did not open")
    pressBack(case: "panel open", press: 1)
    XCTAssertTrue(panel.waitForNonExistence(timeout: 3), "first Back left the panel open")
    XCTAssertEqual(leaves(), 0, "first Back reached the handler")
    XCTAssertTrue(bar.exists, "closing the panel did not bring back the transport bar")
    pressBack(case: "panel open", press: 2)
    XCTAssertTrue(bar.waitForNonExistence(timeout: 3), "second Back left the bar up")
    XCTAssertEqual(leaves(), 0, "second Back reached the handler")
    pressBack(case: "panel open", press: 3)
    XCTAssertTrue(wait(until: { leaves() == 1 }, upTo: 3), "third Back did not reach the handler")
  }

  func testCoverTakesFocusAndBackReachesTheHandlerWithTheBarHidden() {
    launchAndSettle(coverAt: 9)
    XCTAssertTrue(coverButton.waitForExistence(timeout: 15), "cover did not appear")
    XCTAssertTrue(wait(until: { coverButton.hasFocus }, upTo: 3), "cover button has no focus")
    Thread.sleep(forTimeInterval: 3)
    XCTAssertTrue(coverButton.hasFocus, "cover button lost focus across ticks")
    XCTAssertEqual(leaves(), 0)
    pressBack(case: "cover, bar hidden", press: 1)
    XCTAssertTrue(wait(until: { leaves() == 1 }, upTo: 3), "Back did not reach the handler")
  }

  func testCoverTakesFocusAndBackReachesTheHandlerWithTheBarShowing() {
    launchAndSettle(coverAt: 9, coverWhen: "bar")
    XCTAssertFalse(coverButton.exists, "cover appeared with the bar hidden")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(bar.waitForExistence(timeout: 5), "transport bar missing after Select")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(coverButton.waitForExistence(timeout: 10), "cover did not appear")
    XCTAssertTrue(wait(until: { coverButton.hasFocus }, upTo: 3), "cover button has no focus")
    Thread.sleep(forTimeInterval: 3)
    XCTAssertTrue(coverButton.hasFocus, "cover button lost focus across ticks")
    XCTAssertEqual(leaves(), 0)
    pressBack(case: "cover, bar showing", press: 1)
    XCTAssertTrue(wait(until: { leaves() == 1 }, upTo: 3), "Back did not reach the handler")
  }

  func testBackAfterACoverShownOverTheBarGoesAwayFollowsTheBarTheSystemBringsBack() {
    launchAndSettle(coverAt: 9, coverWhen: "bar")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(bar.waitForExistence(timeout: 5), "transport bar missing after Select")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(coverButton.waitForExistence(timeout: 10), "cover did not appear")
    XCTAssertTrue(wait(until: { coverButton.hasFocus }, upTo: 3), "cover button has no focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(coverButton.waitForNonExistence(timeout: 5), "cover did not go away")
    XCTAssertTrue(bar.waitForExistence(timeout: 3), "the system did not bring the bar back")
    XCTAssertTrue(wait(until: { barFlag() == 1 }, upTo: 3), "the model does not know the bar is showing")
    XCTAssertEqual(leaves(), 0)
    pressBack(case: "cover gone, bar back", press: 1)
    XCTAssertTrue(bar.waitForNonExistence(timeout: 3), "first Back left the bar up")
    XCTAssertEqual(leaves(), 0, "first Back reached the handler")
    XCTAssertTrue(wait(until: { barFlag() == 0 }, upTo: 3), "the model still thinks the bar is up")
    pressBack(case: "cover gone, bar back", press: 2)
    XCTAssertTrue(wait(until: { leaves() == 1 }, upTo: 3), "second Back did not reach the handler")
  }

  func testBackWithActionsShowingRemovesThemBeforeTheNextBackLeaves() {
    launchAndSettle(actionsAt: 9)
    XCTAssertTrue(wait(until: { actionCount() == 1 }, upTo: 15), "actions did not appear")
    XCTAssertEqual(leaves(), 0)
    pressBack(case: "actions showing", press: 1)
    XCTAssertTrue(wait(until: { actionCount() == 0 }, upTo: 3), "first Back left the actions up")
    XCTAssertEqual(leaves(), 0, "first Back reached the handler")
    pressBack(case: "actions showing", press: 2)
    XCTAssertTrue(wait(until: { leaves() == 1 }, upTo: 3), "second Back did not reach the handler")
  }

  private func pressBack(case name: String, press: Int) {
    let before = (leaves(), bar.exists, panel.exists)
    XCUIRemote.shared.press(.menu)
    Thread.sleep(forTimeInterval: 1)
    let after = (leaves(), bar.exists, panel.exists)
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

  private func leaves() -> Int {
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

  private func wait(until condition: () -> Bool, upTo limit: TimeInterval) -> Bool {
    let deadline = Date().addingTimeInterval(limit)
    while Date() < deadline {
      if condition() { return true }
      Thread.sleep(forTimeInterval: 0.25)
    }
    return false
  }
}
