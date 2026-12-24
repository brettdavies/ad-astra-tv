import XCTest

@MainActor
final class RemotePressFocusTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var bar: XCUIElement { app.otherElements["Media Controls"] }
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var allVideos: XCUIElement { app.descendants(matching: .any)["allVideosScreen"] }
  private var cells: XCUIElement { app.cells.firstMatch }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func seconds() -> Double { Double(position.value as? String ?? "") ?? 0 }

  private func actionCount() -> Int {
    let value = app.otherElements["controlsState"].value as? String ?? ""
    let field = value.split(separator: " ").first { $0.hasPrefix("actions=") }
    return Int(field?.dropFirst("actions=".count) ?? "") ?? -1
  }

  private func openPlayerWithAnOffer() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launchEnvironment["ACTIONS_AT"] = "9"
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15), "no list")
    app.open(URL(string: "adastratv://play/sample-3")!)
    XCTAssertTrue(position.appears(within: 15), "no player position element")
    XCTAssertTrue(wait(until: { seconds() >= 3 && !bar.exists }, upTo: 20), "transport bar did not hide")
    XCTAssertTrue(wait(until: { actionCount() == 1 }, upTo: 15), "actions did not appear")
    app.waitForFocus()
  }

  private func assertSelectBringsUpTheBar(after delay: TimeInterval) async throws {
    try await openPlayerWithAnOffer()
    XCUIRemote.shared.press(.menu)
    if delay > 0 { _ = wait(upTo: delay) { false } }
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(bar.appears(within: 5), "Select \(delay) s after Back removed the offer did not bring up the bar")
  }

  func testSelectRightAfterBackRemovesTheOfferBringsUpTheBar() async throws {
    try await assertSelectBringsUpTheBar(after: 0)
  }

  func testSelectTenthOfASecondAfterBackRemovesTheOfferBringsUpTheBar() async throws {
    try await assertSelectBringsUpTheBar(after: 0.1)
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
    XCTAssertTrue(app.focusAllVideosCard(), "the All Videos card did not get focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(allVideos.appears(within: 10), "All Videos did not open")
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
