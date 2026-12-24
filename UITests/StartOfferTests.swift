import XCTest

@MainActor
final class StartOfferTests: ShortVersionCase {
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }

  func testAPastLaunchOffersShortVersionAndLeftThenSelectStartsIt() async throws {
    try await openRecordingWithItsOffer()
    XCTAssertTrue(wait(until: { offerIsUp }, upTo: 15), "no offer")
    app.waitForFocus()
    settle(1)
    XCUIRemote.shared.press(.left)
    settle(1)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { abs(seconds() - 2806) < 4 }, upTo: 15), "Short Version did not start at liftoff")
    XCTAssertTrue(partName.appears(within: 5), "no part name")
    waitForTheBarToHide()
    app.waitForFocus()
    showTheBar()
    XCTAssertTrue(subtitle(containing: "Short Version, 1 of").appears(within: 5), "no first subtitle")
  }

  func testASelectJustAfterTheOfferLeavesByItselfLeavesTheVideoPlaying() async throws {
    try await openRecordingWithItsOffer()
    XCTAssertTrue(wait(until: { offerIsUp }, upTo: 15), "no offer")
    XCTAssertTrue(wait(until: { !offerIsUp }, upTo: 15), "the offer stayed up")
    XCUIRemote.shared.press(.select)
    let pressed = seconds()
    XCTAssertTrue(wait(until: { seconds() > pressed + 2 }, upTo: 8), "the video did not play on after Select")
  }

  func testBackInAFreshlyOpenedLiveBroadcastNeverLeavesTheApp() async throws {
    try await DevServer.control(["scenario": "one-live"])
    app.launch()
    XCTAssertTrue(position.appears(within: 15), "the player did not open")
    for _ in 0 ..< 3 where !gallery.exists {
      XCUIRemote.shared.press(.menu)
      _ = gallery.appears(within: 3)
    }
    XCTAssertTrue(gallery.exists, "Back did not reach the list")
    XCTAssertEqual(app.state, .runningForeground, "Back left the app")
  }
}
