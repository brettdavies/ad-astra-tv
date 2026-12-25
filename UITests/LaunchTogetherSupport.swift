import XCTest

@MainActor
class LaunchTogetherUITestCase: MultiviewUITestCase {
  var readoutOfClocks: XCUIElement { app.otherElements["togetherState"] }
  var sharedClock: XCUIElement { element("sharedClock") }

  var clocks: [String: Double] {
    let value = (readoutOfClocks.value as? String) ?? ""
    guard let list = value.split(separator: " ").first(where: { $0.hasPrefix("clocks=") })?.dropFirst("clocks=".count)
    else { return [:] }
    var result: [String: Double] = [:]
    for entry in list.split(separator: ",") {
      let parts = entry.split(separator: ":")
      if parts.count == 2, let seconds = Double(parts[1]) { result[String(parts[0])] = seconds }
    }
    return result
  }

  /// Opens one recording's player, goes to the split from the player's bar, and adds a second recording from the row.
  func openTwoPastLaunches(scenario: String = "past-launch") async throws {
    try await DevServer.control(["scenario": scenario])
    app.launch()
    XCTAssertTrue(gallery.waitForExistence(timeout: 15), "no list")
    try app.open(XCTUnwrap(URL(string: "adastratv://play/sample-1")))
    let position = app.otherElements["playerPosition"]
    XCTAssertTrue(position.waitForExistence(timeout: 15), "the player did not open")
    XCTAssertTrue(wait { (Double(position.value as? String ?? "") ?? 0) > 1 }, "the video did not play")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { barIsUp }, "the player's bar did not show")
    XCTAssertTrue(wait { anythingHasFocus }, "nothing in the bar has focus")
    XCTAssertTrue(wait { barItem.exists }, "the bar has no button for the split")
    XCUIRemote.shared.press(.up)
    _ = wait(upTo: 2) { barItemFocused }
    for _ in 0 ..< 4 where !barItemFocused {
      XCUIRemote.shared.press(.left)
      _ = wait(upTo: 1) { barItemFocused }
    }
    XCTAssertTrue(barItemFocused, "focus did not reach the button")
    pressTheBarButton(opensMenu: true)
    chooseInTheMenu { readout.exists }
    XCTAssertTrue(readout.waitForExistence(timeout: 20), "the split did not open")
    XCTAssertTrue(wait { tiles.map(\.id) == ["sample-1"] }, "it did not open with the one video: \(tiles.map(\.id))")
    XCTAssertTrue(wait { focusIsInTheControls }, "focus did not settle in the controls")
    moveFocus(to: "add-sample-3", pressing: .right, upTo: 8)
    XCTAssertTrue(element("add-sample-3").hasFocus, "focus did not reach the second recording")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { Set(tiles.map(\.id)) == ["sample-1", "sample-3"] }, "the second video was not added: \(tiles.map(\.id))")
  }

  /// The largest gap between the two clocks seen over `seconds`, and how many times both were read.
  func largestGap(over seconds: Double) -> (gap: Double, reads: Int) {
    var largest = 0.0
    var reads = 0
    _ = wait(upTo: seconds) {
      let values = Array(clocks.values)
      if values.count == 2, let low = values.min(), let high = values.max() {
        largest = max(largest, high - low)
        reads += 1
      }
      return false
    }
    return (largest, reads)
  }

  func keepScreen(_ title: String) {
    let screen = XCTAttachment(screenshot: app.screenshot())
    screen.name = title
    screen.lifetime = .keepAlways
    add(screen)
  }

  func keep(_ text: String) {
    let note = XCTAttachment(string: text)
    note.lifetime = .keepAlways
    add(note)
  }

  /// Opens the controls if they are closed and moves focus onto `id`.
  func focus(_ id: String) {
    for _ in 0 ..< 3 where !focusIsInTheControls {
      if !controlsAreOpen {
        XCUIRemote.shared.press(.down)
        XCTAssertTrue(wait { controlsAreOpen }, "Down did not open the controls")
      }
      if !wait(upTo: 3, { focusIsInTheControls }), controlsAreOpen {
        XCUIRemote.shared.press(.menu)
        _ = wait { !controlsAreOpen }
      }
    }
    if !focusIsInTheControls {
      keepScreen("focus is not in the controls: \(readout.value as? String ?? "no readout")")
      keep(app.debugDescription)
    }
    XCTAssertTrue(focusIsInTheControls, "focus did not settle in the controls")
    if !element(id).hasFocus { moveFocus(to: id, pressing: .down, upTo: 3) }
    if !element(id).hasFocus { moveFocus(to: id, pressing: .right, upTo: 6) }
    if !element(id).hasFocus { moveFocus(to: id, pressing: .left, upTo: 6) }
    XCTAssertTrue(element(id).hasFocus, "focus did not reach \(id)")
  }

  func press(_ id: String) {
    focus(id)
    XCUIRemote.shared.press(.select)
  }
}
