import XCTest

@MainActor
final class RemotePressTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var position: XCUIElement { app.otherElements["playerPosition"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  /// AVKit raises the bar by itself on most launches, not all; a launch without it has nothing to test.
  private func launchWithTheBarUp() async throws -> Bool {
    try await DevServer.control(["scenario": "one-live"])
    app.launch()
    return wait(until: { field("bar") == 1 }, upTo: 10)
  }

  private func field(_ name: String) -> Int {
    let readout = app.otherElements["controlsState"]
    guard readout.exists, let value = readout.value as? String else { return -1 }
    let entry = value.split(separator: " ").first { $0.hasPrefix("\(name)=") }
    return Int(entry?.dropFirst(name.count + 1) ?? "") ?? -1
  }

  func testBackRightAfterTheBarComesUpKeepsThePlayerInFront() async throws {
    var launches = 0
    var presses = 0
    while presses < 3, launches < 5 {
      launches += 1
      guard try await launchWithTheBarUp() else {
        app.terminate()
        continue
      }
      presses += 1
      XCUIRemote.shared.press(.menu)
      let left = wait(until: { app.state != .runningForeground || !position.exists }, upTo: 3)
      XCTAssertFalse(left, "the player is not in front, launch \(launches)")
      XCTAssertEqual(field("leaves"), 0, "Back left the player, launch \(launches)")
      app.terminate()
    }
    XCTAssertEqual(presses, 3, "the bar came up in \(presses) of \(launches) launches")
  }
}
