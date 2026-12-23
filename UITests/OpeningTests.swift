import XCTest

@MainActor
final class OpeningTests: XCTestCase {
  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var shellState: String { app.otherElements["shellState"].value as? String ?? "" }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  func testOneLiveOpensThePlayerAndTheListNeverShows() async throws {
    try await DevServer.control(["scenario": "one-live"])
    app.launch()
    XCTAssertTrue(position.waitForExistence(timeout: 15), "the player did not open")
    let start = seconds()
    XCTAssertTrue(wait(until: { seconds() - start >= 2 }, upTo: 15), "the position did not advance")
    XCTAssertTrue(shellState.contains("screens=opening>player "), shellState)
    XCTAssertFalse(shellState.contains("gallery"), shellState)
    XCTAssertFalse(gallery.exists)
  }

  func testNothingLiveShowsTheListAndPlaysNothing() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(gallery.waitForExistence(timeout: 15), "the list did not appear")
    XCTAssertTrue(app.buttons["sample-3"].exists, "the recording has no row")
    try await Task.sleep(for: .seconds(3))
    XCTAssertFalse(position.exists, "something is playing")
    XCTAssertTrue(shellState.contains("players=0"), shellState)
    XCTAssertTrue(shellState.contains("screens=opening>gallery "), shellState)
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
    XCTAssertTrue(message.waitForExistence(timeout: 10), "no message")
    let elapsed = Date().timeIntervalSince(launched)
    XCTAssertGreaterThan(elapsed, 9, "the message came too early")
    XCTAssertLessThan(elapsed, 15)
  }

  func testBackLeavesTheAppFromTheNearBlackOpening() async throws {
    try await DevServer.control(["scenario": "one-live"])
    try await DevServer.control(["hang": "on"])
    app.launch()
    try await Task.sleep(for: .seconds(2))
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "Back did not leave the app")
  }

  func testBackLeavesTheAppFromTheList() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(gallery.waitForExistence(timeout: 15))
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "Back did not leave the app")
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
