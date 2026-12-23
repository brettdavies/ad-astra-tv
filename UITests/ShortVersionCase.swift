import XCTest

@MainActor
class ShortVersionCase: XCTestCase {
  let app = XCUIApplication()
  var position: XCUIElement { app.otherElements["playerPosition"] }
  var panel: XCUIElement { app.otherElements["AVInfoPanelDescriptionView"] }
  var bar: XCUIElement { app.otherElements["Media Controls"] }
  var partName: XCUIElement { app.descendants(matching: .any)["partName"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  func shoot(_ name: String) {
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = name
    shot.lifetime = .keepAlways
    add(shot)
  }

  func button(_ title: String) -> XCUIElement {
    app.buttons.matching(NSPredicate(format: "label CONTAINS %@ OR identifier CONTAINS %@", title, title)).firstMatch
  }

  func subtitle(containing words: String) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
  }

  func waitForTheBarToHide() {
    XCTAssertTrue(wait(until: { seconds() >= 3 && !bar.exists }, upTo: 20), "the transport bar did not hide")
  }

  var offerIsUp: Bool {
    let state = app.otherElements["controlsState"].value as? String ?? ""
    return state.contains("actions=") && !state.hasSuffix("actions=0")
  }

  func dismissTheOffer() {
    guard wait(until: { offerIsUp }, upTo: 4) else { return }
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(wait(until: { !offerIsUp }, upTo: 5), "Back left the offer up")
  }

  func showTheBar() {
    for _ in 0 ..< 3 where !bar.exists {
      XCUIRemote.shared.press(.select)
      _ = bar.waitForExistence(timeout: 3)
    }
    XCTAssertTrue(bar.exists, "the transport bar did not come back")
  }

  func choose(_ title: String) {
    for _ in 0 ..< 3 where !panel.exists {
      XCUIRemote.shared.press(.down)
      _ = panel.waitForExistence(timeout: 4)
    }
    XCTAssertTrue(panel.exists, "the panel did not open")
    XCUIRemote.shared.press(.down)
    let target = button(title)
    XCTAssertTrue(target.waitForExistence(timeout: 5), "the panel has no \(title) button")
    for _ in 0 ..< 4 where !target.hasFocus { XCUIRemote.shared.press(.right) }
    XCTAssertTrue(target.hasFocus, "focus never reached \(title)")
    XCUIRemote.shared.press(.select)
    Thread.sleep(forTimeInterval: 1.5)
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(panel.waitForNonExistence(timeout: 5), "Back left the panel open")
  }

  func openRecording() async throws {
    try await DevServer.control(["scenario": "past-launch"])
    app.launch()
    XCTAssertTrue(app.descendants(matching: .any)["gallery"].waitForExistence(timeout: 15), "no list")
    try app.open(XCTUnwrap(URL(string: "adastratv://play/sample-1")))
    XCTAssertTrue(position.waitForExistence(timeout: 15), "the player did not open")
    waitForTheBarToHide()
  }

  func openBroadcast() async throws {
    try await DevServer.control(["scenario": "one-live"])
    app.launch()
    XCTAssertTrue(position.waitForExistence(timeout: 15), "the player did not open")
    waitForTheBarToHide()
    dismissTheOffer()
  }

  func settle(_ seconds: TimeInterval) {
    Thread.sleep(forTimeInterval: seconds)
  }

  func seconds() -> Double {
    Double(position.value as? String ?? "") ?? 0
  }

  func wait(until condition: () -> Bool, upTo limit: TimeInterval) -> Bool {
    let deadline = Date().addingTimeInterval(limit)
    while Date() < deadline {
      if condition() { return true }
      Thread.sleep(forTimeInterval: 0.25)
    }
    return false
  }
}
