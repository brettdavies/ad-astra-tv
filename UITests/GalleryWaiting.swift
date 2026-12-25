import XCTest

@MainActor
extension XCTestCase {
  func eventually(_ limit: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
    Poll.until(upTo: limit, condition)
  }

  func openTheGallery(_ app: XCUIApplication, scenario: String, extra: [String] = []) async throws {
    try await DevServer.control(["scenario": scenario])
    app.launchArguments += extra
    app.launch()
    XCTAssertTrue(app.descendants(matching: .any)["gallery"].appears(within: 15), "the Gallery did not appear")
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 10), "the first still did not appear")
    XCTAssertTrue(eventually { app.buttons["sample-1"].hasFocus }, "the first still did not get focus")
  }

  func assertTheTopLineIsOneLineAtTheMargins(in app: XCUIApplication, at setting: String) {
    let parts = ["nextLaunchButton", "galleryMultiview", "settingsButton"].map { app.buttons[$0] }
    let frames = parts.map(\.frame)
    for (part, frame) in zip(parts, frames) {
      XCTAssertFalse(frame.isEmpty, "\(part.identifier) has no frame at \(setting)")
      XCTAssertEqual(frame.minY, 60, accuracy: 2, "\(part.identifier) is not at the top margin at \(setting)")
      XCTAssertEqual(frame.height, frames[0].height, accuracy: 2, "\(part.identifier) is not as high as the first button at \(setting)")
    }
    XCTAssertEqual(frames[0].minX, 80, accuracy: 2, "the first button is not at the left margin at \(setting)")
    XCTAssertEqual(frames[2].maxX, 1840, accuracy: 2, "the gear does not end at the right margin at \(setting)")
    XCTAssertLessThanOrEqual(frames[0].maxX, frames[1].minX, "the first button overlaps Multiview at \(setting)")
    XCTAssertLessThanOrEqual(frames[1].maxX, frames[2].minX, "Multiview overlaps the gear at \(setting)")
  }

  func pressBackUntilTheGallery(in app: XCUIApplication) {
    pressBackUntil(app.descendants(matching: .any)["gallery"], in: app)
  }

  /// A Back that only hides the transport bar changes the readout, and a Back that leaves the player raises its leave count.
  func pressBackUntil(_ target: XCUIElement, in app: XCUIApplication) {
    let readout = app.otherElements["controlsState"]
    func text() -> String { readout.exists ? readout.value as? String ?? "" : "" }
    func leaves() -> Int {
      let field = text().split(separator: " ").first { $0.hasPrefix("leaves=") }
      return Int(field?.dropFirst("leaves=".count) ?? "") ?? -1
    }
    for _ in 0 ..< 3 where !target.exists {
      app.waitForFocus()
      guard !target.exists else { return }
      let before = (text: text(), leaves: leaves())
      XCUIRemote.shared.press(.menu)
      _ = Poll.until(upTo: 4) { target.exists || text() != before.text }
      if leaves() > before.leaves { _ = target.appears(within: 5) }
    }
  }

  func focusedButtonID(in app: XCUIApplication) -> String {
    app.buttons.matching(NSPredicate(format: "hasFocus == true")).firstMatch.identifier
  }
}
