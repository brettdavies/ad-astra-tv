import XCTest

@MainActor
final class MomentsTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var info: XCUIElement { app.otherElements["AVInfoPanelDescriptionView"] }
  private var shortVersionCard: XCUIElement { app.buttons["shortVersionCard"] }
  private var bar: XCUIElement { app.otherElements["Media Controls"] }
  private func card(_ id: String) -> XCUIElement { app.buttons["moment-\(id)"] }
  private var anyCard: XCUIElement {
    app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'moment-'")).firstMatch
  }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func play(_ video: String, scenario: String) async throws {
    try await DevServer.control(["scenario": scenario])
    app.launch()
    XCTAssertTrue(app.descendants(matching: .any)["gallery"].appears(within: 15), "no list")
    try app.open(XCTUnwrap(URL(string: "adastratv://play/\(video)")))
    XCTAssertTrue(position.appears(within: 15), "the player did not open")
    waitForTheBarToHide()
    app.dismissTheOffer()
  }

  private func waitForTheBarToHide() {
    XCTAssertTrue(wait(until: { seconds() >= 3 && !bar.exists }, upTo: 20), "the transport bar did not hide")
  }

  private func openMomentsTab() {
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(anyCard.appears(within: 5), "the panel did not open on Moments")
    XCTAssertFalse(info.exists, "Info showed before Moments")
    app.waitForFocusInPanel()
    XCUIRemote.shared.press(.down)
  }

  private func moveTo(_ element: XCUIElement) {
    for _ in 0 ..< 12 where !element.hasFocus { XCUIRemote.shared.press(.right) }
    XCTAssertTrue(element.hasFocus, "focus never reached \(element)")
  }

  func testThePanelOpensOnTheCardForWhereTheViewerIs() async throws {
    try await play("sample-1", scenario: "past-launch")
    openMomentsTab()
    let deorbit = card("event-other-77727")
    moveTo(deorbit)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { seconds() > 80545 }, upTo: 30), "the video did not jump")
    XCTAssertTrue(wait(until: { !anyCard.exists }, upTo: 15), "the panel stayed open")
    for _ in 0 ..< 3 where !anyCard.exists {
      app.waitForFocus()
      XCUIRemote.shared.press(.down)
      _ = anyCard.appears(within: 3)
    }
    XCTAssertTrue(anyCard.exists, "the panel did not reopen on the Moments tab")
    app.waitForFocusInPanel()
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { deorbit.hasFocus }, upTo: 5), "focus did not start on the card for the current place")
  }

  /// A press sent the instant focus lands is dropped, and Left from the first card changes nothing, so it can be sent again.
  private func pressLeftUntilTheShortVersionHasFocus() -> Bool {
    for _ in 0 ..< 3 where !shortVersionCard.hasFocus {
      XCUIRemote.shared.press(.left)
      _ = Poll.until(upTo: 2) { shortVersionCard.hasFocus }
    }
    return shortVersionCard.hasFocus
  }

  func testDownOpensMomentsFirstAndLeftFromStartIsTheShortVersionWhichSelectPlays() async throws {
    try await play("sample-1", scenario: "past-launch")
    openMomentsTab()
    XCTAssertTrue(wait(until: { card("start").hasFocus }, upTo: 5), "focus did not start on Start")
    XCTAssertTrue(pressLeftUntilTheShortVersionHasFocus(), "Left from Start did not reach the Short Version")
    XCTAssertTrue(shortVersionCard.label.hasPrefix("Short Version, "), shortVersionCard.label)
    XCTAssertTrue(shortVersionCard.label.hasSuffix(" minutes"), shortVersionCard.label)
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait(until: { card("start").hasFocus }, upTo: 5), "Right did not return to Start")
    XCTAssertTrue(pressLeftUntilTheShortVersionHasFocus(), "Left did not reach the Short Version again; focus \(app.focusedLabels())")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { abs(seconds() - 2806) < 6 }, upTo: 20), "the Short Version did not start at liftoff")
    XCTAssertTrue(wait(until: { !anyCard.exists && !shortVersionCard.exists }, upTo: 15), "the panel stayed open")
  }

  /// Measured before any card has focus, because a card in focus grows.
  func testTheCardsAreFortyApartAndThreeHundredTwentyByOneHundredSixtyEight() async throws {
    try await play("sample-1", scenario: "past-launch")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(anyCard.appears(within: 5), "the panel did not open on Moments")
    XCTAssertTrue(shortVersionCard.exists, "no Short Version card")
    let frames = [shortVersionCard, card("start"), card("liftoff")].map(\.frame)
    XCTAssertEqual([frames[1].minX - frames[0].maxX, frames[2].minX - frames[1].maxX], [40, 40], "\(frames)")
    XCTAssertEqual(frames[0].size, CGSize(width: 320, height: 168))
  }

  private func seconds() -> Double {
    Double(position.value as? String ?? "") ?? 0
  }
}
