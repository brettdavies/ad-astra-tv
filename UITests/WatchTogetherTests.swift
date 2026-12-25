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

  private func reachTheButton() {
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { barIsUp }, "the player's bar did not show")
    XCTAssertTrue(wait { anythingHasFocus }, "nothing in the bar has focus")
    walkTheBar { barItemFocused }
    XCTAssertTrue(barItemFocused, "focus did not reach Multiview")
  }

  func testTheButtonOpensAMenuInsteadOfMultiview() async throws {
    try await openThePlayer(watching: 8)
    reachTheButton()
    pressTheBarButton()

    XCTAssertFalse(readout.exists, "the button opened Multiview without the menu")
    XCTAssertFalse(page.exists, "the button opened a page without the menu")
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = "menu"
    shot.lifetime = .keepAlways
    add(shot)
  }

  func testBackClosesTheMenuAndReturnsToTheButton() async throws {
    try await openThePlayer(watching: 8)
    reachTheButton()
    pressTheBarButton()

    XCUIRemote.shared.press(.menu)

    XCTAssertTrue(wait { barItemFocused }, "Back did not bring the bar back with the button in focus")
    XCTAssertTrue(barIsUp, "Back took the bar away")
    XCTAssertFalse(readout.exists, "Back opened Multiview")
  }

  func testFocusStartsOnAddAVideoWhichOpensMultiviewWithThisVideoAndBackReturnsToThePlayer() async throws {
    try await openThePlayer(watching: 8)
    reachTheButton()
    pressTheBarButton()
    chooseInTheMenu()

    XCTAssertTrue(readout.appears(within: 20), "Multiview did not open")
    XCTAssertTrue(wait { tiles.map(\.id) == ["sample-1"] }, "it did not open with this video: \(tiles.map(\.id))")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(position.appears(within: 15), "Back did not return to the player")
  }

  func testLaunchTogetherOpensThePageWithItChosenAndBackReturnsPastThePlace() async throws {
    try await openThePlayer(watching: 8)
    let left = seconds
    reachTheButton()
    pressTheBarButton()
    chooseInTheMenu(entry: 1)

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
