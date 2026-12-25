import XCTest

@MainActor
final class PanelActionTests: ShortVersionCase {
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }

  func testWatchLiveAfterCatchUpClosesThePanelReturnsToTheLiveEdgeAndTwoBacksLeave() async throws {
    try await openBroadcast()
    let started = Date()
    let edge = seconds()
    choose("Catch Up")
    XCTAssertTrue(wait(until: { seconds() < edge - 100 }, upTo: 20), "Catch Up did not go back")

    choose("Watch Live")
    XCTAssertTrue(bar.appears(within: 5), "the bar was not up after the panel closed")
    app.waitForFocus()
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(bar.vanishes(within: 3), "the first Back left the bar up")
    XCTAssertTrue(position.exists, "the first Back left the player")

    let expected = { edge + Date().timeIntervalSince(started) }
    XCTAssertTrue(wait(until: { abs(seconds() - expected()) < 15 }, upTo: 30), "Watch Live did not reach the live edge")
    app.waitForFocus()
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(gallery.appears(within: 10), "the second Back did not leave the player")
  }
}
