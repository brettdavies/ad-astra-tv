import XCTest

@MainActor
final class PanelActionTests: ShortVersionCase {
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }

  private func shellField(_ name: String) -> Int {
    let value = app.otherElements["shellState"].value as? String ?? ""
    let part = value.split(separator: " ").first { $0.hasPrefix("\(name)=") }
    return Int(part?.dropFirst(name.count + 1) ?? "") ?? -1
  }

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

  func testStopCatchUpNamesWhatIsPlayingAndClosesThePanel() async throws {
    try await openBroadcast()
    choose("Catch Up")
    XCTAssertTrue(partName.appears(within: 20), "no first part name")
    showTheBar()
    XCTAssertTrue(subtitle(containing: "Catch Up, 1 of 3").appears(within: 5), "no Catch Up subtitle")

    choose("Stop Catch Up")
    showTheBar()
    XCTAssertTrue(subtitle(containing: "min behind").appears(within: 5), "Catch Up kept running")
  }

  func testWatchFromStartAtTheLiveEdgeClosesThePanelAndGoesToTheStart() async throws {
    try await openBroadcast()
    XCTAssertGreaterThan(seconds(), 60, "the stream was not far enough along to tell the start from the edge")
    choose("Watch from Start")
    XCTAssertTrue(wait(until: { seconds() < 15 }, upTo: 20), "Watch from Start did not go to the start")
  }

  func testWatchLiveOnARecordingClosesThePanelAndOpensTheLiveVideo() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15), "no list")
    try app.open(XCTUnwrap(URL(string: "adastratv://play/sample-3")))
    XCTAssertTrue(position.appears(within: 15), "the player did not open")
    waitForTheBarToHide()
    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(wait(until: { offerIsUp }, upTo: 40), "the offer did not appear")
    dismissTheOffer()

    choose("Watch Live")
    XCTAssertTrue(eventually(10) { self.shellField("players") == 1 }, "players: \(shellField("players"))")
    XCTAssertTrue(position.appears(within: 15), "the live video did not open")
    waitForTheBarToHide()

    XCUIRemote.shared.press(.down)
    XCTAssertTrue(eventually(6) { self.panel.exists }, "one Down did not open the panel on the live video")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(
      eventually(5) { self.app.actionButtons(labeled: "Watch from Start").count > 0 },
      "the live video's panel has no Watch from Start button"
    )
  }
}
