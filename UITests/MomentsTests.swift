import XCTest

@MainActor
final class MomentsTests: XCTestCase {
  private let app = XCUIApplication()
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var panel: XCUIElement { app.otherElements["AVInfoPanelDescriptionView"] }
  private var bar: XCUIElement { app.otherElements["Media Controls"] }
  private func card(_ id: String) -> XCUIElement { app.buttons["moment-\(id)"] }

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

  private func openMomentsTab() {
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(panel.waitForExistence(timeout: 5), "the panel did not open")
    XCUIRemote.shared.press(.right)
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
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(label.waitForExistence(timeout: 5), "the label did not show with the controls")
    XCTAssertTrue(label.label.hasPrefix("Payload Deploy in about"), label.label)
  }

  func testAHeldCountdownLabelsThenRunsAgainAfterASlip() async throws {
    try await DevServer.control(["scenario": "hold"])
    try await DevServer.control(["golive": "sample-2"])
    app.launch()
    XCTAssertTrue(position.waitForExistence(timeout: 15), "the player did not open")
    waitForTheBarToHide()
    XCUIRemote.shared.press(.select)
    let label = app.descendants(matching: .any)["headsUp"]
    XCTAssertTrue(label.waitForExistence(timeout: 10), "no label")
    XCTAssertEqual(label.label, "Countdown on hold")
    try await DevServer.control(["slip": 300])
    XCTAssertTrue(wait(until: { label.exists && label.label.hasPrefix("Liftoff in") }, upTo: 20), label.label)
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
