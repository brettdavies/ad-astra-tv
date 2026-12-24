import XCTest

@MainActor
final class WatchTogetherTests: MultiviewUITestCase {
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var seconds: Double { Double(position.value as? String ?? "") ?? 0 }
  private var page: XCUIElement { element("togetherScreen") }

  private var button: XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Watch Together'")).firstMatch
  }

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
  }

  private func focusTheButton() {
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { barIsUp }, "the player's bar did not show")
    XCTAssertTrue(wait { anythingHasFocus }, "nothing in the bar has focus")
    XCUIRemote.shared.press(.up)
    for press in [XCUIRemote.Button.right, .right, .left, .left, .left, .left] where !button.hasFocus {
      XCUIRemote.shared.press(press)
      _ = wait(upTo: 1) { button.hasFocus }
    }
    XCTAssertTrue(button.hasFocus, "focus did not reach Watch Together")
  }

  func testFromAPastLaunchsPlayerTheButtonOpensThePageWithItChosenAndBackReturnsPastThePlace() async throws {
    try await openThePlayer(watching: 8)
    focusTheButton()

    XCUIRemote.shared.press(.select)
    let item = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Launch Together'")).firstMatch
    XCTAssertTrue(item.waitForExistence(timeout: 5), "the menu did not open")
    let left = seconds
    XCUIRemote.shared.press(.select)

    XCTAssertTrue(page.waitForExistence(timeout: 10), "the page did not open")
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
