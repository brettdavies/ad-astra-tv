import XCTest

@MainActor
extension XCTestCase {
  func eventually(_ limit: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(limit)
    while Date() < deadline {
      if condition() { return true }
      Thread.sleep(forTimeInterval: 0.25)
    }
    return condition()
  }

  func focusedButtonID(in app: XCUIApplication) -> String {
    app.buttons.matching(NSPredicate(format: "hasFocus == true")).firstMatch.identifier
  }
}
