import XCTest

@MainActor
final class RemotePressSplitTests: MultiviewUITestCase {
  private func assertTheAppStaysAfterBack(delayAfterSelect delay: Double) async throws {
    try await openSplit(scenario: "two-live")
    XCTAssertTrue(wait { tiles.count == 2 && sound != nil }, "two tiles did not show")
    XCUIRemote.shared.press(.select)
    if delay > 0 { _ = wait(upTo: delay) { false } }
    XCUIRemote.shared.press(.menu)
    let left = wait(until: { app.state != .runningForeground }, upTo: 3)
    XCTAssertFalse(left, "the app is not in front, Back \(delay) s after Select")
    app.terminate()
  }

  func testBackAtOnceAfterAPlayerOpensFromTheSplitKeepsTheAppInFront() async throws {
    try await assertTheAppStaysAfterBack(delayAfterSelect: 0)
  }

  func testBackWhileAPlayerLoadsFromTheSplitKeepsTheAppInFront() async throws {
    try await assertTheAppStaysAfterBack(delayAfterSelect: 0.4)
  }
}
