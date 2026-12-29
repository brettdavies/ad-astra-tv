import XCTest

@MainActor
extension XCUIApplication {
  private static let mostRightPresses = 4
  private static let menusBeforeYear = 2

  /// Down from the stills, then Right along the cards until Browse Videos has focus.
  @discardableResult
  func focusAllVideosCard() -> Bool {
    let card = buttons["allVideos"]
    waitForFocus()
    press(.down, until: { card.hasFocus }, upTo: 3)
    for _ in 0 ..< Self.mostRightPresses where !card.hasFocus {
      press(.right, until: { card.hasFocus }, upTo: 3)
    }
    return card.hasFocus
  }

  /// Chooses All Years in the year menu of the Browse Videos page, while a still on the page has focus.
  func chooseAllYears() -> Bool {
    let rocket = descendants(matching: .any)["menu-rocket"]
    let year = descendants(matching: .any)["menu-year"]
    let choice = cells.containing(NSPredicate(format: "label == %@", "All Years")).firstMatch
    guard year.appears(within: 30) else { return false }
    XCUIRemote.shared.press(.up)
    guard Poll.until(upTo: 5, { rocket.hasFocusInside }) else { return false }
    for _ in 0 ..< Self.menusBeforeYear { XCUIRemote.shared.press(.right) }
    guard Poll.until(upTo: 5, { year.hasFocusInside }) else { return false }
    XCUIRemote.shared.press(.select)
    guard choice.appears(within: 5) else { return false }
    for _ in 0 ..< 24 where !choice.hasFocus { XCUIRemote.shared.press(.down) }
    for _ in 0 ..< 24 where !choice.hasFocus { XCUIRemote.shared.press(.up) }
    guard choice.hasFocus else { return false }
    XCUIRemote.shared.press(.select)
    return choice.vanishes(within: 5)
  }
}
