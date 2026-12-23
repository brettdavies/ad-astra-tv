import XCTest

@MainActor
final class MomentsTests: XCTestCase {
  private let app = XCUIApplication()
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var panel: XCUIElement { app.otherElements["AVInfoPanelDescriptionView"] }
  private var bar: XCUIElement { app.otherElements["Media Controls"] }
  private func card(_ id: String) -> XCUIElement { app.buttons["moment-\(id)"] }
  private var anyCard: XCUIElement {
    app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'moment-'")).firstMatch
  }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func play(_ video: String, scenario: String) async throws {
    try await DevServer.control(["scenario": scenario])
    app.launch()
    XCTAssertTrue(app.descendants(matching: .any)["gallery"].waitForExistence(timeout: 15), "no list")
    try app.open(XCTUnwrap(URL(string: "adastratv://play/\(video)")))
    XCTAssertTrue(position.waitForExistence(timeout: 15), "the player did not open")
    waitForTheBarToHide()
  }

  private func waitForTheBarToHide() {
    XCTAssertTrue(wait(until: { seconds() >= 3 && !bar.exists }, upTo: 20), "the transport bar did not hide")
  }

  private var offerIsUp: Bool {
    let state = app.otherElements["controlsState"].value as? String ?? ""
    return state.contains("actions=") && !state.hasSuffix("actions=0")
  }

  private func showTheBar() {
    if wait(until: { offerIsUp }, upTo: 4) {
      XCUIRemote.shared.press(.menu)
      XCTAssertTrue(wait(until: { !offerIsUp }, upTo: 5), "Back left the offer up")
    }
    for _ in 0 ..< 3 where !bar.exists {
      XCUIRemote.shared.press(.select)
      _ = bar.waitForExistence(timeout: 3)
    }
    XCTAssertTrue(bar.exists, "the transport bar did not come back")
  }

  private func openMomentsTab() {
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(panel.waitForExistence(timeout: 5), "the panel did not open")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(anyCard.waitForExistence(timeout: 5), "the Moments tab did not open")
    XCUIRemote.shared.press(.down)
  }

  private func moveTo(_ element: XCUIElement) {
    for _ in 0 ..< 12 where !element.hasFocus { XCUIRemote.shared.press(.right) }
    XCTAssertTrue(element.hasFocus, "focus never reached \(element)")
  }

  func testChoosingLiftoffInATwentyFourHourRecordingLandsTenSecondsEarly() async throws {
    try await play("sample-1", scenario: "past-launch")
    openMomentsTab()
    let liftoff = card("liftoff")
    XCTAssertTrue(liftoff.waitForExistence(timeout: 5), "the Moments tab has no Liftoff card")
    moveTo(liftoff)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { seconds() > 2000 }, upTo: 10), "the video did not jump")
    XCTAssertEqual(seconds(), 2806, accuracy: 2.5)
  }

  func testAMomentsFileGivesCardsAndAJumpToTenSecondsBeforeTheChosenOne() async throws {
    try await play("sample-4", scenario: "extras")
    openMomentsTab()
    XCTAssertTrue(card("moment-0").waitForExistence(timeout: 5), "the Moments tab has no first card")
    let second = card("moment-1")
    moveTo(second)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { seconds() > 200 }, upTo: 10), "the video did not jump")
    XCTAssertEqual(seconds(), 290, accuracy: 2.5)
  }

  func testTheLabelShowsWithTheControlsAndNotWithoutThem() async throws {
    try await DevServer.control(["scenario": "one-live"])
    app.launch()
    XCTAssertTrue(position.waitForExistence(timeout: 15), "the player did not open")
    waitForTheBarToHide()
    let label = app.descendants(matching: .any)["headsUp"]
    XCTAssertFalse(label.exists, "the label showed with the controls hidden")
    showTheBar()
    XCTAssertTrue(label.waitForExistence(timeout: 5), "the label did not show with the controls")
    XCTAssertTrue(label.label.hasPrefix("Payload Deploy in about"), label.label)
  }

  func testAHeldCountdownLabelsThenRunsAgainAfterASlip() async throws {
    try await DevServer.control(["scenario": "hold"])
    try await DevServer.control(["golive": "sample-2"])
    app.launch()
    XCTAssertTrue(position.waitForExistence(timeout: 15), "the player did not open")
    waitForTheBarToHide()
    showTheBar()
    let label = app.descendants(matching: .any)["headsUp"]
    XCTAssertTrue(label.waitForExistence(timeout: 10), "no label")
    XCTAssertEqual(label.label, "Countdown on hold")
    try await DevServer.control(["slip": 300])
    let running = NSPredicate(format: "exists == true AND label BEGINSWITH 'Liftoff in'")
    XCTAssertTrue(wait(until: { keepTheBarUp(); return running.evaluate(with: label) }, upTo: 40), "the label never ran again")
  }

  private func keepTheBarUp() {
    guard !bar.exists else { return }
    XCUIRemote.shared.press(.select)
    _ = bar.waitForExistence(timeout: 3)
  }

  func testThePanelOpensOnTheCardForWhereTheViewerIs() async throws {
    try await play("sample-1", scenario: "past-launch")
    openMomentsTab()
    let deorbit = card("event-other-77727")
    moveTo(deorbit)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { seconds() > 80545 }, upTo: 30), "the video did not jump")
    XCTAssertTrue(wait(until: { !anyCard.exists }, upTo: 15), "the panel stayed open")
    for _ in 0 ..< 3 where !anyCard.exists {
      XCUIRemote.shared.press(.down)
      _ = anyCard.waitForExistence(timeout: 3)
    }
    XCTAssertTrue(anyCard.exists, "the panel did not reopen on the Moments tab")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { deorbit.hasFocus }, upTo: 5), "focus did not start on the card for the current place")
  }

  private func seconds() -> Double {
    Double(position.value as? String ?? "") ?? 0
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
