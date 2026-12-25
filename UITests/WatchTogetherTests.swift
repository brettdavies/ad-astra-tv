import XCTest

@MainActor
final class WatchTogetherTests: LaunchTogetherUITestCase {
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var seconds: Double { Double(position.value as? String ?? "") ?? 0 }

  private func openThePlayer() async throws {
    try await DevServer.control(["scenario": "landings"])
    app.launch()
    XCTAssertTrue(gallery.waitForExistence(timeout: 15), "no list")
    try app.open(XCTUnwrap(URL(string: "adastratv://play/sample-1")))
    XCTAssertTrue(position.waitForExistence(timeout: 15), "the player did not open")
    XCTAssertTrue(wait(upTo: 40) { seconds > 8 }, "the video did not play past 8 seconds")
    app.dismissTheOffer()
  }

  private func reachTheButton() {
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { barIsUp }, "the player's bar did not show")
    XCTAssertTrue(wait { anythingHasFocus }, "nothing in the bar has focus")
    walkTheBar { barItemFocused }
    XCTAssertTrue(barItemFocused, "focus did not reach Multiview")
  }

  private func openTheMenuEntry(_ entry: Int) {
    reachTheButton()
    pressTheBarButton()
    chooseInTheMenu(entry: entry)
  }

  func testTheBarsButtonOpensAMenuWhoseEntriesOpenTheSplitAndThePages() async throws {
    try await openThePlayer()
    let left = seconds

    reachTheButton()
    pressTheBarButton()
    XCTAssertFalse(readout.exists, "the button opened Multiview without the menu")
    XCTAssertFalse(page.exists, "the button opened a page without the menu")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(wait { barItemFocused }, "Back did not bring the bar back with the button in focus")
    XCTAssertTrue(barIsUp, "Back took the bar away")
    XCTAssertFalse(readout.exists, "Back opened Multiview")

    pressTheBarButton()
    chooseInTheMenu()
    XCTAssertTrue(readout.appears(within: 20), "Add a Video did not open Multiview")
    XCTAssertTrue(wait { tiles.map(\.id) == ["sample-1"] }, "it did not open with this video: \(tiles.map(\.id))")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(position.appears(within: 15), "Back did not return to the player")
    XCTAssertTrue(wait(upTo: 8) { seconds > left - 1 }, "the video came back at \(seconds) from Multiview, over a second before \(left)")
    let leftForThePage = seconds

    openTheMenuEntry(1)
    XCTAssertTrue(page.appears(within: 10), "Launch Together did not open its page")
    XCTAssertTrue(wait { stills.first?.hasFocus ?? false }, "focus did not start on the first still")
    XCTAssertTrue(wait { element("chosen-sample-1").exists }, "this launch is not in the list")
    XCTAssertEqual(chosenCount, 1, "more than this launch is chosen")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(position.waitForExistence(timeout: 15), "Back did not return to the video")
    XCTAssertTrue(wait(upTo: 8) { seconds >= leftForThePage }, "the video came back at \(seconds), before \(leftForThePage)")

    openTheMenuEntry(2)
    XCTAssertTrue(page.appears(within: 10), "Land Together did not open its page")
    XCTAssertTrue(wait { element("chosen-sample-1").exists }, "this launch is not in the list")
    XCTAssertEqual(element("menu-kind").value as? String, "Booster Landings", "the page is not set to landings")
    XCTAssertEqual(element("launchCount").label, "4 landings", "the page counts another number of landings")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(position.waitForExistence(timeout: 15), "Back did not return to the video")
    pressBackUntilTheGallery(in: app)
    XCTAssertTrue(gallery.exists, "the player's Back no longer leads to the Gallery")
  }
}
