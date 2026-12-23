import XCTest

@MainActor
final class LaunchTests: XCTestCase {
  override func setUp() {
    continueAfterFailure = false
  }

  func testPlaybackAdvancesWithinFifteenSeconds() {
    let launched = Date()
    let app = XCUIApplication()
    app.launch()

    let position = app.otherElements["playerPosition"]
    XCTAssertTrue(position.waitForExistence(timeout: 15), "no player position element")
    let start = seconds(position)

    let remaining = 15 - Date().timeIntervalSince(launched)
    XCTAssertTrue(
      wait(until: { seconds(position) - start >= 2 }, upTo: remaining),
      "position stayed within 2 s of \(start) for the last \(String(format: "%.1f", remaining)) s of the 15 s budget"
    )
  }

  func testSelectShowsTransportBar() {
    let app = XCUIApplication()
    app.launch()

    let position = app.otherElements["playerPosition"]
    XCTAssertTrue(position.waitForExistence(timeout: 15), "no player position element")
    let bar = app.otherElements["Media Controls"]
    XCTAssertTrue(wait(until: { seconds(position) >= 3 && !bar.exists }, upTo: 20), "transport bar did not hide")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(bar.waitForExistence(timeout: 5), "transport bar missing after Select")
  }

  private func seconds(_ element: XCUIElement) -> Double {
    Double(element.value as? String ?? "") ?? 0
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
