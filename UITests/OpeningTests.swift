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

  func testALongNearBlackOpeningShowsASpinnerAndBackLeavesTheApp() async throws {
    try await DevServer.control(["scenario": "one-live"])
    try await DevServer.control(["hang": "on"])
    app.launch()
    XCTAssertTrue(wait(until: { shellState.hasPrefix("screens=opening ") }, upTo: 5), shellState)
    let corner = CGRect(x: 1700, y: 900, width: 140, height: 120)
    let spinner = wait(upTo: 8) {
      guard let bitmap = try? Bitmap(XCUIScreen.main.screenshot().image) else { return false }
      return bitmap.brightest(in: corner, scale: CGFloat(bitmap.width) / 1920) > 0.05
    }
    XCTAssertTrue(spinner, "no spinner; \(shellState)")
    XCTAssertTrue(shellState.hasPrefix("screens=opening "), shellState)

    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "Back did not leave the app")
  }

  func testBackWhileALivestreamsOpeningPictureIsUpKeepsTheAppInFront() async throws {
    try await DevServer.control(["scenario": "one-live"])
    // A stream that gives no frame leaves the picture up.
    try await DevServer.control(["stall": "sample-1"])
    app.launch()
    let picture = app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH ', loading'")).firstMatch
    XCTAssertTrue(wait(until: { picture.exists }, upTo: 15), "no opening picture; \(shellState)")

    XCUIRemote.shared.press(.menu)

    XCTAssertFalse(app.wait(for: .runningBackground, timeout: 5), "Back left the app")
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 10), "Back did not lead to the Gallery; \(shellState)")
  }
}
