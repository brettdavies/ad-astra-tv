import XCTest

@MainActor
final class OpeningTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var shellState: String {
    let readout = app.otherElements["shellState"]
    return readout.exists ? readout.value as? String ?? "" : ""
  }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  func testOneLiveOpensThePlayerAndTheListNeverShows() async throws {
    try await DevServer.control(["scenario": "one-live"])
    let launched = Date()
    app.launch()
    XCTAssertTrue(position.appears(within: 15), "the player did not open")
    XCTAssertTrue(wait(until: { seconds() > 0 }, upTo: 15), "the player did not start")
    let start = seconds()
    let remaining = 15 - Date().timeIntervalSince(launched)
    XCTAssertTrue(
      wait(until: { seconds() - start >= 2 }, upTo: remaining),
      "the position stayed within 2 s of \(start) for the last \(String(format: "%.1f", remaining)) s of the 15 s budget"
    )
    XCTAssertTrue(shellState.contains("screens=opening>player "), shellState)
    XCTAssertFalse(shellState.contains("gallery"), shellState)
    XCTAssertFalse(gallery.exists)
  }

  func testNothingLiveShowsTheListAndPlaysNothing() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15), "the list did not appear")
    XCTAssertTrue(app.buttons["sample-3"].appears(within: 5), "the recording has no row")
    XCTAssertTrue(wait(until: { shellState.contains("screens=opening>gallery ") }, upTo: 5), shellState)
    XCTAssertTrue(shellState.contains("players=0"), shellState)
    XCTAssertFalse(position.exists, "something is playing")
  }

  func testNothingSavedAndNoAnswerShowsNearBlackThenTheMessageAtTenSeconds() async throws {
    try await DevServer.control(["scenario": "one-live"])
    try await DevServer.control(["hang": "on"])
    let launched = Date()
    app.launch()
    let message = app.staticTexts["Videos aren't available right now."]
    try await Task.sleep(for: .seconds(6))
    XCTAssertFalse(gallery.exists)
    XCTAssertFalse(position.exists)
    XCTAssertFalse(message.exists, "the message showed before the request gave up")
    XCTAssertTrue(message.appears(within: 10), "no message")
    let elapsed = Date().timeIntervalSince(launched)
    XCTAssertGreaterThan(elapsed, 9, "the message came too early")
    XCTAssertLessThan(elapsed, 15)
  }

  func testBackLeavesTheAppFromTheNearBlackOpening() async throws {
    try await DevServer.control(["scenario": "one-live"])
    try await DevServer.control(["hang": "on"])
    app.launch()
    XCTAssertTrue(wait(until: { shellState.hasPrefix("screens=opening ") }, upTo: 5), shellState)
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "Back did not leave the app")
  }

  private func seconds() -> Double {
    Double(position.value as? String ?? "") ?? 0
  }
}
