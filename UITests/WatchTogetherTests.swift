import XCTest

@MainActor
final class WatchTogetherTests: MultiviewUITestCase {
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var seconds: Double { Double(position.value as? String ?? "") ?? 0 }
  private var page: XCUIElement { element("togetherScreen") }

  private var stills: [XCUIElement] {
    app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'sample-'")).allElementsBoundByIndex
      .filter { $0.frame.minX >= 0 && $0.frame.width > 100 }
  }

  private func openThePlayer(watching limit: Double) async throws {
    try await DevServer.control(["scenario": "past-launch"])
    app.launch()
    XCTAssertTrue(gallery.waitForExistence(timeout: 15), "no list")
    try app.open(XCTUnwrap(URL(string: "adastratv://play/sample-1")))
    XCTAssertTrue(position.waitForExistence(timeout: 15), "the player did not open")
    XCTAssertTrue(wait(upTo: 40) { seconds > limit }, "the video did not play past \(limit) seconds")
    app.dismissTheOffer()
  }

  private func openTheMenu() {
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { barIsUp }, "the player's bar did not show")
    XCTAssertTrue(wait { anythingHasFocus }, "nothing in the bar has focus")
    walkTheBar { barItemFocused }
    XCTAssertTrue(barItemFocused, "focus did not reach Multiview")
    pressTheBarButton(opensMenu: true)
  }

  private func moveDown(to title: String) {
    for _ in 0 ..< 3 where !menuItem(title).hasFocus {
      XCUIRemote.shared.press(.down)
      _ = wait(upTo: 1) { menuItem(title).hasFocus }
    }
    XCTAssertTrue(menuItem(title).hasFocus, "Down did not reach \(title)")
  }

  func testTheButtonOpensAMenuHoldingAddAVideoFirstAndLaunchTogether() async throws {
    try await openThePlayer(watching: 8)
    openTheMenu()

    XCTAssertTrue(menuItem("Launch Together").exists, "the menu has no Launch Together")
    XCTAssertTrue(menuItem("Add a Video").hasFocus, "focus did not start on Add a Video")
  }

  func testBackClosesTheMenuAndReturnsToTheButton() async throws {
    try await openThePlayer(watching: 8)
    openTheMenu()

    XCUIRemote.shared.press(.menu)

    XCTAssertTrue(wait { !menuItem("Add a Video").exists }, "Back did not close the menu")
    XCTAssertTrue(wait { barItemFocused }, "focus did not return to the button")
    XCTAssertTrue(barIsUp, "Back took the bar away")
  }

  func testAddAVideoOpensMultiviewWithThisVideoAndBackReturnsToThePlace() async throws {
    try await openThePlayer(watching: 8)
    openTheMenu()
    let left = seconds

    chooseInTheMenu { readout.exists }

    XCTAssertTrue(readout.appears(within: 20), "Multiview did not open")
    XCTAssertTrue(wait { tiles.map(\.id) == ["sample-1"] }, "it did not open with this video: \(tiles.map(\.id))")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(position.appears(within: 15), "Back did not return to the video")
    XCTAssertTrue(wait(upTo: 8) { seconds >= left }, "the video came back at \(seconds), before \(left)")
  }

  func testLaunchTogetherOpensThePageWithItChosenAndBackReturnsPastThePlace() async throws {
    try await openThePlayer(watching: 8)
    openTheMenu()
    moveDown(to: "Launch Together")
    let left = seconds

    chooseInTheMenu { page.exists }

    XCTAssertTrue(page.appears(within: 10), "the page did not open")
    XCTAssertTrue(wait { stills.first?.hasFocus ?? false }, "focus did not start on the first still")
    XCTAssertTrue(wait { element("chosen-sample-1").exists }, "this launch is not in the list")
    XCTAssertEqual(stills.filter { $0.label.contains("chosen, ") }.count, 1, "more than this launch is chosen")

    XCUIRemote.shared.press(.menu)

    XCTAssertTrue(position.waitForExistence(timeout: 15), "Back did not return to the video")
    XCTAssertTrue(wait(upTo: 8) { seconds >= left }, "the video came back at \(seconds), before \(left)")
    pressBackUntilTheGallery(in: app)
    XCTAssertTrue(gallery.exists, "the player's Back no longer leads to the Gallery")
  }
}
