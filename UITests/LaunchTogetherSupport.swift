import XCTest

@MainActor
class LaunchTogetherUITestCase: MultiviewUITestCase {
  var readoutOfClocks: XCUIElement { app.otherElements["togetherState"] }
  var sharedClock: XCUIElement { element("sharedClock") }
  var page: XCUIElement { element("togetherScreen") }
  var start: XCUIElement { app.buttons["start"] }
  var playersOpen: Int? { field("players=").flatMap(Int.init) }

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

  /// The stills as one picture of the page shows them: a list that scrolls drops rows between two looks.
  var stills: [any XCUIElementSnapshot] {
    guard let page = try? app.snapshot() else { return [] }
    return Self.stills(in: page)
  }

  private static func stills(in element: any XCUIElementSnapshot) -> [any XCUIElementSnapshot] {
    let isStill = element.elementType == .button && element.identifier.hasPrefix("sample-")
      && element.frame.minX >= 0 && element.frame.width > 100
    return (isStill ? [element] : []) + element.children.flatMap { stills(in: $0) }
  }

  var chosenRows: [String] {
    app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'chosen-'")).allElementsBoundByIndex.map(\.identifier)
  }

  var chosenCount: Int { stills.filter { $0.label.contains("chosen, ") }.count }

  /// Opens the Gallery's card `id` on the development server's `scenario` and waits until the first still has focus.
  func openTogetherPage(scenario: String, card id: String) async throws {
    try await DevServer.control(["scenario": scenario])
    app.launch()
    XCTAssertTrue(gallery.appears(within: 20), "the Gallery did not appear")
    let card = app.buttons[id]
    XCTAssertTrue(card.appears(within: 10), "the \(id) card is missing")
    app.waitForFocus()
    app.press(.down, until: { card.hasFocus }, upTo: 2)
    for _ in 0 ..< 3 where !card.hasFocus { app.press(.right, until: { card.hasFocus }, upTo: 2) }
    XCTAssertTrue(card.hasFocus, "focus did not reach the \(id) card")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(page.appears(within: 10), "the page did not open")
    XCTAssertTrue(wait(until: { self.stills.first?.hasFocus ?? false }, upTo: 10), "the first still has no focus")
  }

  func focusStart() {
    for _ in 0 ..< 6 where !start.hasFocus {
      app.press(.right, until: { start.hasFocus }, upTo: 1.5)
    }
    XCTAssertTrue(start.hasFocus, "Right did not reach Start")
  }

  /// Waits for the pictures a Start opened to have clocks, with the controls closed and the shared clock over them.
  func waitForTheClocks(pictures count: Int) {
    XCTAssertTrue(readout.appears(within: 20), "the pictures did not open")
    XCTAssertTrue(wait(upTo: 40) { clocks.count == count }, "the clocks did not show: \(clocks)")
    if controlsAreOpen { XCUIRemote.shared.press(.menu) }
    XCTAssertTrue(wait { !controlsAreOpen }, "the controls did not close")
    XCTAssertTrue(sharedClock.appears(within: 20), "the shared clock did not show")
  }

  /// Home, then back into the app: the same pictures play again with the sound and the shared clock where they were.
  func goHomeAndBack() {
    let pictures = Set(tiles.map(\.id))
    let soundBefore = sound
    XCUIDevice.shared.press(.home)
    XCTAssertTrue(app.wait(for: .runningBackground, timeout: 20), "the app stayed in front")
    app.activate()
    XCTAssertTrue(
      wait(upTo: 30) { readout.exists && tiles.count == pictures.count && tiles.allSatisfy { $0.state == "playing" } },
      "the pictures did not play again"
    )
    XCTAssertEqual(Set(tiles.map(\.id)), pictures, "the pictures changed")
    XCTAssertEqual(sound, soundBefore, "the sound moved")
    XCTAssertTrue(sharedClock.waitForExistence(timeout: 10), "the mode went off")
    XCTAssertEqual(playersOpen, pictures.count, "another player was opened")
    XCTAssertTrue(wait(upTo: 10) { currentSpread(pictures: pictures.count) < 0.5 }, "the clocks are apart: \(clocks)")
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
    if !element(id).hasFocus, videoHasFocus { moveFocus(to: id, pressing: .up, upTo: 1) }
    moveFocusAlongTheRow(to: id)
    XCTAssertTrue(element(id).hasFocus, "focus did not reach \(id)")
  }

  func press(_ id: String) {
    focus(id)
    XCUIRemote.shared.press(.select)
  }
}
