import XCTest

@MainActor
final class OpeningTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var shellState: String {
    let readout = app.otherElements["shellState"]
    return readout.exists ? readout.value as? String ?? "" : ""
  }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  func testBackLeavesTheAppFromTheNearBlackOpening() async throws {
    try await DevServer.control(["scenario": "one-live"])
    try await DevServer.control(["hang": "on"])
    app.launch()
    XCTAssertTrue(wait(until: { shellState.hasPrefix("screens=opening ") }, upTo: 5), shellState)
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "Back did not leave the app")
  }
}
