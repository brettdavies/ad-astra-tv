import XCTest

@MainActor
final class ShortVersionTests: ShortVersionCase {
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }

  func testAPastLaunchOffersShortVersionAndRightMovesFromTheFirstPartToTheSecond() async throws {
    try await openRecordingWithItsOffer()
    XCTAssertTrue(wait(until: { offerIsUp }, upTo: 15), "no offer")
    app.waitForFocus()
    let before = app.focusedButtonLabels()
    XCUIRemote.shared.press(.left)
    _ = wait(until: { app.focusedButtonLabels() != before }, upTo: 1.5)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { abs(seconds() - 2806) < 4 }, upTo: 15), "Short Version did not start at liftoff")
    XCTAssertTrue(partName.appears(within: 5), "no part name")
    XCTAssertEqual(partName.label, "Liftoff")
    waitForTheBarToHide()
    app.waitForFocus()
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait(until: { abs(seconds() - 3175) < 4 }, upTo: 15), "Right did not reach the second part")
    XCTAssertTrue(wait(until: { partName.exists && partName.label == "Booster Landing 1" }, upTo: 5), "no second part name")
    // Select with the bar hidden pauses the video, so it comes after every check that needs the video playing.
    waitForTheBarToHide()
    app.waitForFocus()
    showTheBar()
    XCTAssertTrue(subtitle(containing: "Short Version, 2 of 2").appears(within: 5), "the subtitle did not change")
  }

  func testDownClosesALongRecordingsOfferAndASecondDownOpensThePanelWithTheShortVersion() async throws {
    try await openRecordingWithItsOffer()
    XCTAssertTrue(wait(until: { offerIsUp }, upTo: 15), "no offer")
    app.waitForFocus()
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { !offerIsUp }, upTo: 3), "Down left the offer up")
    app.waitForFocus()
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(app.buttons["shortVersionCard"].appears(within: 5), "a second Down did not open the panel on the Short Version")
  }

  func testCatchUpWalksThePartsToTheLiveEdgeWherePlayPauseHoldsAndBackLeavesToTheList() async throws {
    try await openBroadcast()
    let started = Date()
    let edge = seconds()
    choose("Catch Up")
    XCTAssertTrue(wait(until: { seconds() < edge - 100 }, upTo: 20), "Catch Up did not go back")
    XCTAssertTrue(partName.appears(within: 10), "no first part name")
    var name = partName.label
    waitForTheBarToHide()
    for number in 2 ... 3 {
      app.waitForFocus()
      XCUIRemote.shared.press(.right)
      let previous = name
      XCTAssertTrue(wait(until: { partName.exists && partName.label != previous }, upTo: 25), "Right did not reach part \(number)")
      name = partName.label
      let reached = seconds()
      XCTAssertTrue(wait(until: { seconds() > reached + 0.5 }, upTo: 5), "part \(number) did not play")
    }
    app.waitForFocus()
    XCUIRemote.shared.press(.right)
    let expected = { edge + Date().timeIntervalSince(started) }
    XCTAssertTrue(wait(until: { abs(seconds() - expected()) < 15 }, upTo: 30), "Catch Up did not reach the live edge")

    let atEdge = seconds()
    XCTAssertTrue(wait(until: { seconds() > atEdge + 0.5 }, upTo: 5), "the live edge did not play")
    app.waitForFocus()
    XCUIRemote.shared.press(.playPause)
    XCTAssertTrue(isHolding(for: 0.6), "Play/Pause did not stop the video")
    let stopped = seconds()
    XCUIRemote.shared.press(.playPause)
    XCTAssertTrue(wait(until: { seconds() > stopped + 1.5 }, upTo: 5), "the second Play/Pause did not run the video")

    pressBackUntilTheGallery(in: app)
    XCTAssertTrue(gallery.exists, "Back did not reach the list")
    XCTAssertEqual(app.state, .runningForeground, "Back left the app")
  }
}
