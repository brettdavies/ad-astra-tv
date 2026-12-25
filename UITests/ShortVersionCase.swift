import XCTest

@MainActor
class ShortVersionCase: XCTestCase, Polling {
  let app = XCUIApplication()
  var position: XCUIElement { app.otherElements["playerPosition"] }
  var panel: XCUIElement { app.otherElements["AVInfoPanelDescriptionView"] }
  var bar: XCUIElement { app.otherElements["Media Controls"] }
  var partName: XCUIElement { app.descendants(matching: .any)["partName"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  func shoot(_ name: String) {
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = name
    shot.lifetime = .keepAlways
    add(shot)
  }

  func subtitle(containing words: String) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
  }

  func waitForTheBarToHide() {
    XCTAssertTrue(wait(until: { seconds() >= 3 && !bar.exists }, upTo: 20), "the transport bar did not hide")
  }

  var offerIsUp: Bool { app.offerIsUp }

  func dismissTheOffer() { app.dismissTheOffer() }

  func showTheBar() {
    for _ in 0 ..< 3 where !bar.exists {
      XCUIRemote.shared.press(.select)
      _ = bar.appears(within: 3)
    }
    XCTAssertTrue(bar.exists, "the transport bar did not come back")
  }

  func choose(_ title: String) {
    let problem = app.chooseInPanel(title)
    if problem != nil { shoot("panel-\(title)") }
    XCTAssertNil(problem)
  }

  func openRecordingWithItsOffer() async throws {
    try await DevServer.control(["scenario": "past-launch"])
    app.launch()
    XCTAssertTrue(app.descendants(matching: .any)["gallery"].appears(within: 15), "no list")
    try app.open(XCTUnwrap(URL(string: "adastratv://play/sample-1")))
    XCTAssertTrue(position.appears(within: 15), "the player did not open")
  }

  func openBroadcast() async throws {
    try await DevServer.control(["scenario": "one-live"])
    app.launch()
    XCTAssertTrue(position.appears(within: 15), "the player did not open")
    waitForTheBarToHide()
    dismissTheOffer()
  }

  func seconds() -> Double {
    Double(position.value as? String ?? "") ?? 0
  }

  /// True once the position has stood still for `span` seconds, looking for at most 8 s.
  func isHolding(for span: TimeInterval) -> Bool {
    var last = seconds()
    var since = Date()
    return eventually(8) {
      let now = seconds()
      if now != last {
        last = now
        since = Date()
      }
      return Date().timeIntervalSince(since) >= span
    }
  }
}

@MainActor
extension XCUIApplication {
  /// The player's readout counts the contextual buttons on screen, so an offer is up while it counts any.
  var offerIsUp: Bool {
    let state = otherElements["controlsState"].value as? String ?? ""
    return state.contains("actions=") && !state.hasSuffix("actions=0")
  }

  /// One number of a `name=number` readout, -1 while the readout or the name is missing.
  func readoutField(_ readout: String, _ name: String) -> Int {
    guard otherElements[readout].exists else { return -1 }
    let value = otherElements[readout].value as? String ?? ""
    let part = value.split(separator: " ").first { $0.hasPrefix("\(name)=") }
    return Int(part?.dropFirst(name.count + 1) ?? "") ?? -1
  }

  /// One number of the player's `controlsState` readout, -1 while it is missing.
  func controlsField(_ name: String) -> Int { readoutField("controlsState", name) }

  /// Back removes an opening offer and changes nothing else, so a test that meets one by chance starts from the same place.
  func dismissTheOffer() {
    guard Poll.until(upTo: 4, { offerIsUp }) else { return }
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(Poll.until(upTo: 5) { !offerIsUp }, "Back left the offer up")
    waitForFocus()
  }

  private var infoPanel: XCUIElement { otherElements["AVInfoPanelDescriptionView"] }

  /// "Watch Live" is also an item of the transport bar and "Catch Up" part of "Stop Catch Up", so labels match exactly.
  func actionButtons(labeled title: String) -> XCUIElementQuery {
    buttons.matching(NSPredicate(format: "label == %@", title))
  }

  func focusedButtonLabels() -> [String] {
    buttons.matching(NSPredicate(format: "hasFocus == true")).allElementsBoundByIndex.map(\.label)
  }

  /// Where focus is and what the player and the shell report, for a failure message.
  private var readout: String {
    let focused = descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
    let focus = focused.exists ? "\(focused.elementType.rawValue):\(focused.identifier)|\(focused.label)" : "none"
    let state = { (id: String) in self.otherElements[id].exists ? self.otherElements[id].value as? String ?? "-" : "-" }
    return "focus \(focus), controlsState \(state("controlsState")), shellState \(state("shellState"))"
  }

  /// Opens the panel with this action's button in it. The panel keeps the actions it opened with, so a missing button means close it and open it again.
  private func openPanel(offering title: String) -> String? {
    for attempt in 0 ..< 3 {
      for _ in 0 ..< 3 where !infoPanel.exists {
        XCUIRemote.shared.press(.down)
        _ = infoPanel.appears(within: 4)
      }
      guard infoPanel.exists else { return "the panel did not open; \(readout)" }
      waitForFocusInPanel()
      XCUIRemote.shared.press(.down)
      if Poll.until(upTo: 3, { actionButtons(labeled: title).count > 0 }) { return nil }
      guard attempt < 2 else { break }
      XCUIRemote.shared.press(.menu)
      _ = infoPanel.vanishes(within: 5)
      waitForFocus()
    }
    return "the panel has no \(title) button"
  }

  /// Opens the panel, presses the action button with this label, and waits for the panel to close. Returns what went wrong.
  func chooseInPanel(_ title: String) -> String? {
    if let problem = openPanel(offering: title) { return problem }
    _ = Poll.until(upTo: 3) { !focusedButtonLabels().isEmpty }
    for direction in [XCUIRemote.Button.right, .down, .right, .down] where !focusedButtonLabels().contains(title) {
      let before = focusedButtonLabels()
      XCUIRemote.shared.press(direction)
      _ = Poll.until(upTo: 1.5) { focusedButtonLabels() != before }
    }
    guard focusedButtonLabels().contains(title), infoPanel.exists else {
      return "focus never reached \(title) in the panel; focused \(focusedButtonLabels())"
    }
    XCUIRemote.shared.press(.select)
    return infoPanel.vanishes(within: 5) ? nil : "\(title) left the panel open"
  }
}
