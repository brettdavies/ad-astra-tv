import XCTest

@MainActor
class MultiviewUITestCase: XCTestCase {
  let app = XCUIApplication()

  struct Tile {
    let id: String
    let phase: String
    let state: String
    let hasSound: Bool
  }

  var readout: XCUIElement { app.otherElements["multiviewState"] }
  var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  var shellState: String { app.otherElements["shellState"].value as? String ?? "" }
  var sound: String? { field("sound=").flatMap { $0 == "none" ? nil : $0 } }
  var controlsAreOpen: Bool { field("controls=") == "open" }

  var barIsUp: Bool { (app.otherElements["controlsState"].value as? String ?? "").contains("bar=1") }

  var barItem: XCUIElement {
    app.descendants(matching: .any).matching(
      NSPredicate(format: "label == 'Multiview' OR identifier == 'Multiview'")
    ).firstMatch
  }

  var barItemFocused: Bool { barItem.exists && barItem.hasFocus }

  var anythingHasFocus: Bool {
    app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).count > 0
  }

  var focusIsInTheControls: Bool {
    let controls = app.descendants(matching: .any).matching(
      NSPredicate(format: "identifier BEGINSWITH 'add-' OR identifier BEGINSWITH 'control-'")
    )
    return controls.allElementsBoundByIndex.contains { $0.hasFocus }
  }

  var soundHasFocus: Bool { sound.map { element("tile-\($0)").hasFocus } ?? false }

  var tiles: [Tile] {
    guard let list = field("tiles=") else { return [] }
    return list.split(separator: ",").compactMap { entry in
      let parts = entry.split(separator: ":").map(String.init)
      guard parts.count == 4 else { return nil }
      return Tile(id: parts[0], phase: parts[1], state: parts[2], hasSound: parts[3] == "sound")
    }
  }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  func element(_ id: String) -> XCUIElement {
    app.descendants(matching: .any)[id]
  }

  func openSplit(scenario: String, waitsForTheFirstControlsToClose: Bool = true) async throws {
    try await DevServer.control(["scenario": scenario])
    app.launch()
    XCTAssertTrue(readout.waitForExistence(timeout: 20), "the split did not open")
    if waitsForTheFirstControlsToClose {
      XCTAssertTrue(wait(upTo: 20) { field("controls=") == "closed" }, "the first-time controls stayed open")
      XCTAssertTrue(wait { soundHasFocus }, "focus did not settle on the picture with the sound")
    }
  }

  func openOneVideo() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(gallery.waitForExistence(timeout: 15))
    let button = app.buttons["galleryMultiview"]
    XCTAssertTrue(button.waitForExistence(timeout: 10), "the list has no button for it")
    XCUIRemote.shared.press(.up)
    for _ in 0 ..< 4 where !button.hasFocus {
      XCUIRemote.shared.press(.right)
      _ = wait(upTo: 1) { button.hasFocus }
    }
    XCTAssertTrue(button.hasFocus, "focus did not reach the button")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(readout.waitForExistence(timeout: 20), "the split did not open")
  }

  func moveFocus(to id: String, pressing direction: XCUIRemote.Button, upTo presses: Int = 6) {
    for _ in 0 ..< presses where !element(id).hasFocus {
      XCUIRemote.shared.press(direction)
      _ = wait(upTo: 1) { element(id).hasFocus }
    }
  }

  func title(of id: String) -> String {
    "Sample Flight \(id.dropFirst("sample-".count))"
  }

  func field(_ name: String) -> String? {
    (readout.value as? String)?.split(separator: " ").first { $0.hasPrefix(name) }.map { String($0.dropFirst(name.count)) }
  }

  func wait(upTo limit: TimeInterval = 15, _ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(limit)
    while Date() < deadline {
      if condition() { return true }
      Thread.sleep(forTimeInterval: 0.25)
    }
    return false
  }
}
