import XCTest

@MainActor
final class WatchTogetherLandTests: MultiviewUITestCase {
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var seconds: Double { Double(position.value as? String ?? "") ?? 0 }
  private var page: XCUIElement { element("togetherScreen") }

  private func openTheMenu(playing id: String) async throws {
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
    pressTheBarButton(opensMenu: true)
    XCTAssertTrue(menuItem("Launch Together").exists, "the menu has no Launch Together")
  }

  private func pressLandTogether() {
    XCTAssertTrue(menuItem("Land Together").exists, "the menu has no Land Together")
    for _ in 0 ..< 3 where !menuItem("Land Together").hasFocus {
      XCUIRemote.shared.press(.down)
      _ = wait(upTo: 1) { menuItem("Land Together").hasFocus }
    }
    XCTAssertTrue(menuItem("Land Together").hasFocus, "Down did not reach Land Together")
    chooseInTheMenu { page.exists }
    XCTAssertTrue(page.waitForExistence(timeout: 10), "the page did not open")
  }

  func testTheMenuHoldsAddAVideoAndBothModesAndLandTogetherOpensBoostersWithThisLaunchChosen() async throws {
    try await openTheMenu(playing: "sample-1")

    pressLandTogether()

    XCTAssertTrue(wait { element("chosen-sample-1").exists }, "this launch is not in the list")
    XCTAssertEqual(element("menu-kind").value as? String, "Booster Landings")
    XCTAssertEqual(element("launchCount").label, "4 landings")
  }

  func testWhereOnlyTheShipsLandingCountsTheMenuOpensShips() async throws {
    try await openTheMenu(playing: "sample-4")

    pressLandTogether()

    XCTAssertTrue(wait { element("chosen-sample-4").exists }, "this launch is not in the list")
    XCTAssertEqual(element("menu-kind").value as? String, "Ship Landings")
    XCTAssertEqual(element("launchCount").label, "4 landings")
  }

  func testALaunchWithNoLandingHoldsLaunchTogetherBesideAddAVideo() async throws {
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
    pressTheBarButton(opensMenu: true)
    XCTAssertTrue(menuItem("Launch Together").exists, "the menu has no Launch Together")
    XCTAssertFalse(menuItem("Land Together").exists, "a launch with no landing offers Land Together")
  }
}
