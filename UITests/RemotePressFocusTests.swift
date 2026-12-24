import XCTest

@MainActor
final class RemotePressFocusTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var bar: XCUIElement { app.otherElements["Media Controls"] }
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }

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
}
