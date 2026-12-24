import XCTest

extension XCUIElement {
  /// A focused `Menu` reports focus on an unlabelled element inside its button, not on the button itself.
  var hasFocusInside: Bool {
    hasFocus || descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch.exists
  }
}
