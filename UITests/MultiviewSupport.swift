import XCTest

@MainActor
class MultiviewUITestCase: XCTestCase, Polling {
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
  var hintIsShown: Bool { field("hint=") == "shown" }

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
    app.descendants(matching: .any).matching(
      NSPredicate(format: "(identifier BEGINSWITH 'add-' OR identifier BEGINSWITH 'control-') AND hasFocus == true")
    ).count > 0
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

  func openSplit(scenario: String) async throws {
    try await DevServer.control(["scenario": scenario])
    app.launch()
    XCTAssertTrue(readout.appears(within: 20), "the split did not open")
    XCTAssertTrue(wait { soundHasFocus }, "focus did not settle on the picture with the sound")
  }

  /// With two pictures every picture is a bottom one, so one Down opens the controls.
  func pressDownForTheControls() {
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { controlsAreOpen }, "Down did not open the controls")
  }

  func menuItem(_ title: String) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title)).firstMatch
  }

  /// Select on the menu's focused entry until `done`; a press sent as focus arrives can be lost, and the menu stays up then.
  func chooseInTheMenu(until done: () -> Bool) {
    for _ in 0 ..< 3 where !done() {
      XCUIRemote.shared.press(.select)
      _ = wait(upTo: 4, done)
    }
  }

  /// Select on the bar's Multiview button. A past launch that can join a mode gets a menu, which then holds the focus.
  func pressTheBarButton(opensMenu: Bool) {
    XCUIRemote.shared.press(.select)
    guard opensMenu else { return }
    XCTAssertTrue(menuItem("Add a Video").appears(within: 5), "the menu did not open")
    XCTAssertTrue(wait { menuItem("Add a Video").hasFocus }, "focus did not start on Add a Video")
  }

  func openOneVideo() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15))
    let button = app.buttons["galleryMultiview"]
    XCTAssertTrue(button.appears(within: 10), "the list has no button for it")
    XCUIRemote.shared.press(.up)
    for _ in 0 ..< 4 where !button.hasFocus {
      XCUIRemote.shared.press(.right)
      _ = wait(upTo: 1) { button.hasFocus }
    }
    XCTAssertTrue(button.hasFocus, "focus did not reach the button")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(readout.appears(within: 20), "the split did not open")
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
}
