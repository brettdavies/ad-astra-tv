import XCTest

@MainActor
final class StyleTests: XCTestCase {
  override func setUp() {
    continueAfterFailure = false
  }

  func testALongTitleKeepsItsTimeABrokenPictureKeepsItsFrameAndTheLargestTextGrowsOnlyWhatShould() {
    let normalApp = launch()
    let card = normalApp.otherElements["card.broken"]
    XCTAssertTrue(card.appears(within: 10), "no card")
    assertTheBrokenCardIsWhole(card, in: normalApp)

    let fitted = frame("fitted", in: normalApp)
    let time = frame("fitted.time", in: normalApp)
    let button = frame("button.fitted", in: normalApp)
    let line = frame("line.reference", in: normalApp)
    let naturalTime = frame("time.reference", in: normalApp)
    XCTAssertLessThanOrEqual(fitted.height, line.height + 1, "title wrapped onto a second line")
    XCTAssertGreaterThanOrEqual(time.width, naturalTime.width - 0.5, "time was cut")
    XCTAssertLessThanOrEqual(time.maxX, button.maxX, "time sits outside the button")
    XCTAssertLessThanOrEqual(button.width, 620.5, "button is wider than its limit")
    XCTAssertGreaterThanOrEqual(button.width, 600, "title was cut short of the limit")
    assertTheBrokenCardIsWhole(card, in: normalApp)

    let normal = ["display", "caption", "button.addA"].map { frame($0, in: normalApp) }
    normalApp.terminate()

    let largestApp = launch(["-AATTextSize", "largest"])
    let largest = ["display", "caption", "button.addA"].map { frame($0, in: largestApp) }
    XCTAssertEqual(largest[0].height, normal[0].height, accuracy: 0.5, "the 96-point title changed size")
    XCTAssertEqual(largest[0].width, normal[0].width, accuracy: 0.5, "the 96-point title changed width")
    XCTAssertGreaterThan(largest[1].height, normal[1].height, "caption did not grow")
    XCTAssertGreaterThan(largest[1].width, normal[1].width, "caption text did not grow")
    XCTAssertGreaterThan(largest[2].height, normal[2].height, "button did not grow")
    XCTAssertGreaterThan(largest[2].width, normal[2].width, "button text did not grow")
  }

  private func assertTheBrokenCardIsWhole(_ card: XCUIElement, in app: XCUIApplication) {
    XCTAssertTrue(card.label.hasPrefix("A title for a card whose picture address cannot be reached"), card.label)
    let size = frame("card.broken", in: app)
    XCTAssertEqual(size.width, 320, accuracy: 0.5)
    XCTAssertGreaterThanOrEqual(size.height, 180, "the still collapsed")
  }

  private func launch(_ extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-AATPreview", "styles"] + extra
    app.launch()
    XCTAssertTrue(app.staticTexts["holdsTimers"].appears(within: 15), "preview did not open")
    return app
  }

  private func frame(_ id: String, in app: XCUIApplication) -> CGRect {
    let readout = app.otherElements["frame.\(id)"]
    XCTAssertTrue(readout.appears(within: 10), "no frame readout for \(id)")
    let numbers = (readout.value as? String ?? "").split(separator: ",").compactMap { Double($0) }
    XCTAssertEqual(numbers.count, 4, "bad frame value for \(id)")
    return CGRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3])
  }
}
