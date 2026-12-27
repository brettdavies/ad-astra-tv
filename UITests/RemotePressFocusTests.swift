import XCTest

@MainActor
final class RemotePressFocusTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var allVideos: XCUIElement { app.descendants(matching: .any)["allVideosScreen"] }
  private var cells: XCUIElement { app.cells.firstMatch }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func isFocused(_ id: String) -> Bool { app.descendants(matching: .any)[id].hasFocusInside }

  private func isOnAStill() -> Bool {
    let focused = app.buttons.matching(NSPredicate(format: "hasFocus == true")).firstMatch
    return focused.exists && focused.identifier.hasPrefix("sample-")
  }

  func testRightAfterAFilterMenuClosesWithBackNeverGoesToAStillAndReachesTheNextMenu() async throws {
    try await DevServer.control(["scenario": "years"])
    app.launchArguments += ["-AATTextSize", "largest"]
    app.launch()
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 20), "the first still did not appear")
    XCTAssertTrue(app.focusAllVideosCard(), "the Browse Videos card did not get focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(allVideos.appears(within: 10), "Browse Videos did not open")
    XCTAssertTrue(wait(upTo: 5) { app.buttons["sample-1"].hasFocus }, "the first still has no focus")
    XCUIRemote.shared.press(.up)
    let menus = ["menu-rocket", "menu-site", "menu-year"]
    XCTAssertTrue(wait(upTo: 5) { isFocused(menus[0]) }, "Up did not reach the first menu")
    for (index, menu) in menus.dropLast().enumerated() {
      let next = menus[index + 1]
      XCUIRemote.shared.press(.select)
      XCTAssertTrue(cells.appears(within: 5), "\(menu) did not open")
      XCUIRemote.shared.press(.menu)
      XCTAssertTrue(cells.vanishes(within: 5), "Back did not close \(menu)")
      for _ in 0 ..< 8 where !isFocused(next) {
        XCUIRemote.shared.press(.right)
        XCTAssertFalse(isOnAStill(), "Right after \(menu) closed went to a still")
      }
      XCTAssertTrue(isFocused(next), "Right did not reach \(next)")
    }
  }
}
