import XCTest

@MainActor
extension XCTestCase {
  func eventually(_ limit: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
    Poll.until(upTo: limit, condition)
  }

  func pressBackUntilTheGallery(in app: XCUIApplication) {
    let gallery = app.descendants(matching: .any)["gallery"]
    let readout = app.otherElements["controlsState"]
    func text() -> String { readout.exists ? readout.value as? String ?? "" : "" }
    func leaves() -> Int {
      let field = text().split(separator: " ").first { $0.hasPrefix("leaves=") }
      return Int(field?.dropFirst("leaves=".count) ?? "") ?? -1
    }
    for _ in 0 ..< 3 where !gallery.exists {
      app.waitForFocus()
      guard !gallery.exists else { return }
      let before = (text: text(), leaves: leaves())
      XCUIRemote.shared.press(.menu)
      _ = Poll.until(upTo: 4) { gallery.exists || text() != before.text }
      if leaves() > before.leaves { _ = gallery.appears(within: 5) }
    }
  }

  func focusedButtonID(in app: XCUIApplication) -> String {
    app.buttons.matching(NSPredicate(format: "hasFocus == true")).firstMatch.identifier
  }
}
