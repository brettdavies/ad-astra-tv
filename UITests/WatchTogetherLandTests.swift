import XCTest

@MainActor
final class WatchTogetherLandTests: MultiviewUITestCase {
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var seconds: Double { Double(position.value as? String ?? "") ?? 0 }
  private var page: XCUIElement { element("togetherScreen") }

  private func reachTheButton(playing id: String) async throws {
    try await DevServer.control(["scenario": "landings"])
    app.launch()
    XCTAssertTrue(gallery.waitForExistence(timeout: 15), "no list")
    try app.open(XCTUnwrap(URL(string: "adastratv://play/\(id)")))
    XCTAssertTrue(position.waitForExistence(timeout: 15), "the player did not open")
    XCTAssertTrue(wait(upTo: 40) { seconds > 8 }, "the video did not play")
    app.dismissTheOffer()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { barIsUp }, "the player's bar did not show")
    XCTAssertTrue(wait { anythingHasFocus }, "nothing in the bar has focus")
    walkTheBar { barItemFocused }
    XCTAssertTrue(barItemFocused, "focus did not reach Multiview")
  }

  private func pressLandTogether() {
    pressTheBarButton()
    chooseInTheMenu(entry: 2)
    XCTAssertTrue(page.appears(within: 10), "the page did not open")
  }

  func testLandTogetherIsThirdInTheMenuAndOpensBoostersWithThisLaunchChosen() async throws {
    try await reachTheButton(playing: "sample-1")

    pressLandTogether()

    XCTAssertTrue(wait { element("chosen-sample-1").exists }, "this launch is not in the list")
    XCTAssertEqual(element("menu-kind").value as? String, "Booster Landings")
    XCTAssertEqual(element("launchCount").label, "4 landings")
  }

  func testWhereOnlyTheShipsLandingCountsTheMenuOpensShips() async throws {
    try await reachTheButton(playing: "sample-4")

    pressLandTogether()

    XCTAssertTrue(wait { element("chosen-sample-4").exists }, "this launch is not in the list")
    XCTAssertEqual(element("menu-kind").value as? String, "Ship Landings")
    XCTAssertEqual(element("launchCount").label, "4 landings")
  }

  func testALaunchWithNoLandingHasNothingBelowLaunchTogether() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(gallery.waitForExistence(timeout: 15), "no list")
    try app.open(XCTUnwrap(URL(string: "adastratv://play/sample-1")))
    XCTAssertTrue(position.waitForExistence(timeout: 15), "the player did not open")
    app.dismissTheOffer()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { barIsUp }, "the player's bar did not show")
    XCTAssertTrue(wait { anythingHasFocus }, "nothing in the bar has focus")
    walkTheBar { barItemFocused }

    pressTheBarButton()
    chooseInTheMenu(entry: 2)

    XCTAssertTrue(page.appears(within: 10), "the page did not open")
    XCTAssertFalse(element("menu-kind").exists, "a launch with no landing offers Land Together")
  }
}
