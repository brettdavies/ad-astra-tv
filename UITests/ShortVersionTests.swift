import XCTest

@MainActor
final class ShortVersionTests: XCTestCase {
  private let app = XCUIApplication()
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var panel: XCUIElement { app.otherElements["AVInfoPanelDescriptionView"] }
  private var bar: XCUIElement { app.otherElements["Media Controls"] }
  private var partName: XCUIElement { app.descendants(matching: .any)["partName"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func button(_ title: String) -> XCUIElement {
    app.buttons.matching(NSPredicate(format: "label CONTAINS %@ OR identifier CONTAINS %@", title, title)).firstMatch
  }

  private func subtitle(containing words: String) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
  }

  private func waitForTheBarToHide() {
    XCTAssertTrue(wait(until: { seconds() >= 3 && !bar.exists }, upTo: 20), "the transport bar did not hide")
  }

  private var offerIsUp: Bool {
    let state = app.otherElements["controlsState"].value as? String ?? ""
    return state.contains("actions=") && !state.hasSuffix("actions=0")
  }

  private func dismissTheOffer() {
    guard wait(until: { offerIsUp }, upTo: 4) else { return }
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(wait(until: { !offerIsUp }, upTo: 5), "Back left the offer up")
  }

  private func showTheBar() {
    for _ in 0 ..< 3 where !bar.exists {
      XCUIRemote.shared.press(.select)
      _ = bar.waitForExistence(timeout: 3)
    }
    XCTAssertTrue(bar.exists, "the transport bar did not come back")
  }

  private func choose(_ title: String) {
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(panel.waitForExistence(timeout: 5), "the panel did not open")
    XCUIRemote.shared.press(.down)
    let target = button(title)
    XCTAssertTrue(target.waitForExistence(timeout: 5), "the panel has no \(title) button")
    for _ in 0 ..< 4 where !target.hasFocus { XCUIRemote.shared.press(.right) }
    XCTAssertTrue(target.hasFocus, "focus never reached \(title)")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { !panel.exists }, upTo: 10), "the panel stayed open")
  }

  private func openRecording() async throws {
    try await DevServer.control(["scenario": "past-launch"])
    app.launch()
    XCTAssertTrue(app.descendants(matching: .any)["gallery"].waitForExistence(timeout: 15), "no list")
    try app.open(XCTUnwrap(URL(string: "adastratv://play/sample-1")))
    XCTAssertTrue(position.waitForExistence(timeout: 15), "the player did not open")
    waitForTheBarToHide()
  }

  func testRightMovesFromTheFirstPartToTheSecondAndTheSubtitleSaysSo() async throws {
    try await openRecording()
    choose("Short Version")
    XCTAssertTrue(wait(until: { abs(seconds() - 2806) < 4 }, upTo: 15), "the first part did not start at liftoff")
    XCTAssertTrue(partName.waitForExistence(timeout: 5), "no part name")
    XCTAssertEqual(partName.label, "Liftoff")
    showTheBar()
    XCTAssertTrue(subtitle(containing: "Short Version, 1 of 2").waitForExistence(timeout: 5), "no first subtitle")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait(until: { abs(seconds() - 3175) < 4 }, upTo: 15), "Right did not reach the second part")
    XCTAssertTrue(subtitle(containing: "Short Version, 2 of 2").waitForExistence(timeout: 5), "the subtitle did not change")
    XCTAssertEqual(partName.label, "Booster Landing 1")
  }

  func testRightOnTheLastPartAndLeftOnTheFirstDoNothing() async throws {
    try await openRecording()
    choose("Short Version")
    XCTAssertTrue(wait(until: { abs(seconds() - 2806) < 4 }, upTo: 15), "the first part did not start")
    let before = seconds()
    XCUIRemote.shared.press(.left)
    _ = wait(until: { false }, upTo: 2)
    XCTAssertGreaterThanOrEqual(seconds(), before, "Left on the first part moved the video back")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait(until: { abs(seconds() - 3175) < 4 }, upTo: 15), "Right did not reach the second part")
    XCUIRemote.shared.press(.right)
    _ = wait(until: { false }, upTo: 2)
    XCTAssertTrue((3170 ... 3200).contains(seconds()), "Right on the last part moved the video to \(seconds())")
  }

  func testCatchUpWalksThreePartsAndLandsAtTheLiveEdge() async throws {
    try await DevServer.control(["scenario": "one-live"])
    app.launch()
    XCTAssertTrue(position.waitForExistence(timeout: 15), "the player did not open")
    waitForTheBarToHide()
    dismissTheOffer()
    let started = Date()
    let edge = seconds()
    choose("Catch Up")
    XCTAssertTrue(wait(until: { seconds() < edge - 100 }, upTo: 20), "Catch Up did not go back")
    showTheBar()
    XCTAssertTrue(subtitle(containing: "Catch Up, 1 of 3").waitForExistence(timeout: 5), "no first subtitle")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(subtitle(containing: "Catch Up, 2 of 3").waitForExistence(timeout: 10), "no second subtitle")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(subtitle(containing: "Catch Up, 3 of 3").waitForExistence(timeout: 10), "no third subtitle")
    XCUIRemote.shared.press(.right)
    let expected = { edge + Date().timeIntervalSince(started) }
    XCTAssertTrue(wait(until: { abs(seconds() - expected()) < 15 }, upTo: 20), "Catch Up did not reach the live edge")
    XCTAssertFalse(subtitle(containing: "Catch Up").exists, "the subtitle stayed after Catch Up ended")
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
