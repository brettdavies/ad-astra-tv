import XCTest

enum Poll {
  static let interval: TimeInterval = 0.1

  @MainActor
  static func until(upTo limit: TimeInterval, _ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(limit)
    repeat {
      if condition() { return true }
      Thread.sleep(forTimeInterval: interval)
    } while Date() < deadline
    return condition()
  }
}

/// A protocol, not an `XCTestCase` extension: a class's own `wait` of the same shape would not compile against an extension method.
@MainActor
protocol Polling {}

extension Polling {
  func wait(until condition: () -> Bool, upTo limit: TimeInterval) -> Bool {
    Poll.until(upTo: limit, condition)
  }

  func wait(upTo limit: TimeInterval = 15, _ condition: () -> Bool) -> Bool {
    Poll.until(upTo: limit, condition)
  }
}

extension XCUIElement {
  /// waitForExistence and waitForNonExistence look once a second, so an element already there costs a second.
  func appears(within limit: TimeInterval) -> Bool {
    Poll.until(upTo: limit) { exists }
  }

  func vanishes(within limit: TimeInterval) -> Bool {
    Poll.until(upTo: limit) { !exists }
  }
}

@MainActor
extension XCUIApplication {
  private var holdsFocus: Bool {
    descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch.exists
  }

  /// A press sent while focus moves between views is dropped, so a press that follows a screen change waits for this first.
  @discardableResult
  func waitForFocus(upTo limit: TimeInterval = 3) -> Bool {
    Poll.until(upTo: limit) { holdsFocus }
  }

  /// The info panel's own views never report focus, and the player's full-screen view keeps it until the panel has finished opening.
  @discardableResult
  func waitForFocusInPanel(upTo limit: TimeInterval = 3) -> Bool {
    Poll.until(upTo: limit) { !holdsFocus }
  }
}
