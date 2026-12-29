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
  var fullScreenLabelIsShown: Bool { field("fullScreen=") == "shown" }
  var shelfLabel: String {
    let label = element("controlsRemoteLabel")
    return label.exists ? label.value as? String ?? "" : "closed"
  }

  var doneLabelIsShown: Bool { shelfLabel == "Done" }
  var returnLabelIsShown: Bool { element("multiviewLabel").value as? String == "shown" }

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

  var videoHasFocus: Bool {
    app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'add-' AND hasFocus == true")).count > 0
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

  /// Select on the bar's button, which opens a menu. The menu's entries are out of reach of the app's tree, so it counts
  /// as open once the focus has left the button, and a press sent before that is lost. The player takes the bar and the
  /// menu away a few seconds after the last press, so the presses that follow come without further queries.
  func pressTheBarButton() {
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { !barItemFocused }, "the menu did not take the focus from the button")
  }

  /// Takes the menu's entry at `index`; focus starts on the first. Select is sent once, since a second press would land
  /// on whatever the first one opened.
  func chooseInTheMenu(entry index: Int = 0) {
    for _ in 0 ..< index { XCUIRemote.shared.press(.down) }
    XCUIRemote.shared.press(.select)
  }

  func openOneVideo(scenario: String = "nothing-live") async throws {
    try await DevServer.control(["scenario": scenario])
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15), "the Gallery did not appear")
    let button = app.buttons["galleryMultiview"]
    XCTAssertTrue(button.appears(within: 10), "the list has no button for it")
    XCUIRemote.shared.press(.up)
    for _ in 0 ..< 4 where !button.hasFocus {
      app.press(.right, until: { button.hasFocus }, upTo: 1)
    }
    XCTAssertTrue(button.hasFocus, "focus did not reach the button")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(readout.appears(within: 20), "the split did not open")
  }

  func moveFocus(to id: String, pressing direction: XCUIRemote.Button, upTo presses: Int = 6) {
    for _ in 0 ..< presses where !element(id).hasFocus {
      app.press(direction, until: { element(id).hasFocus }, upTo: 1)
    }
  }

  /// Left or Right, whichever leads to `id` from the element in focus.
  func moveFocusAlongTheRow(to id: String) {
    for _ in 0 ..< 12 where !element(id).hasFocus {
      let isRight = element(id).frame.minX > app.focusedFrame?.minX ?? 0
      app.press(isRight ? .right : .left, until: { element(id).hasFocus }, upTo: 1)
    }
  }

  func title(of id: String) -> String {
    "Sample Flight \(id.dropFirst("sample-".count))"
  }

  func field(_ name: String) -> String? {
    (readout.value as? String)?.split(separator: " ").first { $0.hasPrefix(name) }.map { String($0.dropFirst(name.count)) }
  }

  /// Up from the bar's own focus, then a bounded walk along its items until `reached` holds.
  func walkTheBar(until reached: () -> Bool) {
    XCUIRemote.shared.press(.up)
    for press in [XCUIRemote.Button.right, .right, .left, .left, .left, .left] where !reached() {
      XCUIRemote.shared.press(press)
      _ = wait(upTo: 1) { reached() }
    }
  }
}
