import XCTest

@MainActor
final class StyleTests: XCTestCase {
  override func setUp() {
    continueAfterFailure = false
  }

  func testLongTitleKeepsItsTimeOnOneLine() {
    let app = launch()

    let fitted = frame("fitted", in: app)
    let time = frame("fitted.time", in: app)
    let button = frame("button.fitted", in: app)
    let line = frame("line.reference", in: app)
    let naturalTime = frame("time.reference", in: app)

    XCTAssertLessThanOrEqual(fitted.height, line.height + 1, "title wrapped onto a second line")
    XCTAssertGreaterThanOrEqual(time.width, naturalTime.width - 0.5, "time was cut")
    XCTAssertLessThanOrEqual(time.maxX, button.maxX, "time sits outside the button")
    XCTAssertLessThanOrEqual(button.width, 620.5, "button is wider than its limit")
    XCTAssertGreaterThanOrEqual(button.width, 600, "title was cut short of the limit")
  }

  func testBrokenPictureKeepsTitleAndFrame() {
    let app = launch()
    let card = app.otherElements["card.broken"]
    XCTAssertTrue(card.waitForExistence(timeout: 10), "no card")

    for _ in 0 ..< 2 {
      XCTAssertTrue(card.label.hasPrefix("A title for a card whose picture address cannot be reached"), card.label)
      let size = frame("card.broken", in: app)
      XCTAssertEqual(size.width, 320, accuracy: 0.5)
      XCTAssertGreaterThanOrEqual(size.height, 180, "the still collapsed")
      Thread.sleep(forTimeInterval: 3)
    }
  }

  func testLargestTextGrowsButtonsAndCaptionsButNotTheDisplayTitle() {
    let normalApp = launch()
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

  func testWakeReasonsKeepTheScreenAwakeUntilAllAreRemoved() {
    let app = launch()
    let idle = app.staticTexts["idleTimerDisabled"]
    XCTAssertTrue(idle.waitForExistence(timeout: 10), "no readout")
    XCTAssertTrue(idle.label.hasSuffix("false"), idle.label)

    focus(app.buttons["wake.addA"])
    XCUIRemote.shared.press(.select)
    focus(app.buttons["wake.addB"])
    XCUIRemote.shared.press(.select)
    focus(app.buttons["wake.removeA"])
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { idle.label.hasSuffix("true") }, "one reason removed, but not awake: \(idle.label)")

    focus(app.buttons["wake.removeB"])
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { idle.label.hasSuffix("false") }, "both reasons removed, but awake: \(idle.label)")
  }

  func testVoiceOverHoldsTimers() {
    let plain = launch()
    XCTAssertTrue(plain.staticTexts["holdsTimers"].label.hasSuffix("false"))
    plain.terminate()

    let spoken = launch(["-AATVoiceOver", "YES"])
    XCTAssertTrue(spoken.staticTexts["holdsTimers"].label.hasSuffix("true"))
  }

  private func launch(_ extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-AATPreview", "styles"] + extra
    app.launch()
    XCTAssertTrue(app.staticTexts["holdsTimers"].waitForExistence(timeout: 15), "preview did not open")
    return app
  }

  private func frame(_ id: String, in app: XCUIApplication) -> CGRect {
    let readout = app.otherElements["frame.\(id)"]
    XCTAssertTrue(readout.waitForExistence(timeout: 10), "no frame readout for \(id)")
    let numbers = (readout.value as? String ?? "").split(separator: ",").compactMap { Double($0) }
    XCTAssertEqual(numbers.count, 4, "bad frame value for \(id)")
    return CGRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3])
  }

  private func focus(_ element: XCUIElement) {
    let moves: [XCUIRemote.Button] = [.right, .right, .right, .left, .left, .left]
    for move in moves {
      if element.hasFocus { break }
      XCUIRemote.shared.press(move)
      Thread.sleep(forTimeInterval: 0.3)
    }
    XCTAssertTrue(element.hasFocus, "\(element.identifier) did not take focus")
  }

  private func wait(for limit: TimeInterval = 5, until condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(limit)
    while Date() < deadline {
      if condition() { return true }
      Thread.sleep(forTimeInterval: 0.25)
    }
    return false
  }
}
