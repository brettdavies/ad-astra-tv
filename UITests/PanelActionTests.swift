import XCTest

@MainActor
final class PanelActionTests: ShortVersionCase {
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }

  func testWatchLiveFromTheBarAfterCatchUpReturnsToTheLiveEdgeAndThreeBacksLeave() async throws {
    try await watchLiveAfterCatchUp(focusStartsOnABarControl: true)
  }

  func testWithVideoDescriptionsOnTheInfoButtonsCloseThePanelAndWatchLiveReturnsToTheLiveEdge() async throws {
    app.launchArguments += ["-videoDescriptions", "<true/>"]
    try await watchLiveAfterCatchUp()
  }

  private func watchLiveAfterCatchUp(focusStartsOnABarControl: Bool = false) async throws {
    try await openBroadcast()
    let started = Date()
    let edge = seconds()
    choose("Catch Up")
    XCTAssertTrue(wait(until: { seconds() < edge - 100 }, upTo: 20), "Catch Up did not go back")

    choose("Watch Live")
    XCTAssertTrue(bar.appears(within: 5), "the bar was not up after the panel closed")
    app.waitForFocus()
    if focusStartsOnABarControl {
      XCTAssertTrue(wait(until: { !app.focusedLabels().isEmpty }, upTo: 5), "no bar control had focus")
      let control = app.focusedLabels()
      XCUIRemote.shared.press(.menu)
      XCTAssertTrue(wait(until: { app.focusedLabels() != control }, upTo: 5), "Back left focus on the bar control")
      XCTAssertTrue(bar.exists, "Back left the bar from a control in its top row")
    }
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
