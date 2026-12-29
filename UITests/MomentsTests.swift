import XCTest

@MainActor
final class MomentsTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var info: XCUIElement { app.otherElements["AVInfoPanelDescriptionView"] }
  private var shortVersionCard: XCUIElement { app.buttons["shortVersionCard"] }
  private var videosTab: XCUIElement { app.descendants(matching: .any)["videosTab"] }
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

  private func assertTheLabelNamesThePressThatOpensThePanel() {
    let label = app.otherElements["momentsLabel"]
    XCTAssertTrue(wait(until: { label.value as? String == "shown" }, upTo: 4), "no label after the offer")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(anyCard.appears(within: 5), "one Down did not open the panel on Moments")
    XCTAssertEqual(label.value as? String, "hidden", "the label stayed over the panel")
  }

  func testThePanelOpensOnTheCardForWhereTheViewerIs() async throws {
    try await play("sample-1", scenario: "past-launch")
    openMomentsTab()
    let deorbit = card("event-other-77727")
    moveTo(deorbit)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { seconds() > 80545 }, upTo: 30), "the video did not jump")
    XCTAssertTrue(wait(until: { !anyCard.exists }, upTo: 3), "the panel stayed over the moment")
    for _ in 0 ..< 3 where !anyCard.exists {
      app.waitForFocus()
      XCUIRemote.shared.press(.down)
      _ = anyCard.appears(within: 3)
    }
    XCTAssertTrue(anyCard.exists, "the panel did not reopen on the Moments tab")
    app.waitForFocusInPanel()
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { deorbit.hasFocus }, upTo: 5), "focus did not start on the card for the current place")
    settle(deorbit)
    let cards = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'moment-' OR identifier == 'shortVersionCard'"))
    let lefts = cards.allElementsBoundByIndex.map(\.frame).filter { $0.maxX > 80 }.map(\.minX)
    XCTAssertEqual(lefts.min() ?? 0, 80, accuracy: 1, "the row opened with a card cut off at the left: \(lefts)")
    XCTAssertLessThanOrEqual(deorbit.frame.maxX, 1860, "the current card runs off the screen: \(deorbit.frame)")
  }

  /// A press sent the instant focus lands is dropped, and Left from the first card changes nothing, so it can be sent again.
  private func pressLeftUntilTheShortVersionHasFocus() -> Bool {
    for _ in 0 ..< 3 where !shortVersionCard.hasFocus {
      XCUIRemote.shared.press(.left)
      _ = Poll.until(upTo: 2) { shortVersionCard.hasFocus }
    }
    settle(shortVersionCard)
    return shortVersionCard.hasFocus
  }

  func testDownOpensMomentsFirstAndLeftFromStartIsTheShortVersionWhichSelectPlays() async throws {
    try await play("sample-1", scenario: "past-launch")
    openMomentsTab()
    XCTAssertTrue(wait(until: { card("start").hasFocus }, upTo: 5), "focus did not start on Start")
    settle(card("start"))
    XCTAssertTrue(pressLeftUntilTheShortVersionHasFocus(), "Left from Start did not reach the Short Version")
    XCTAssertTrue(shortVersionCard.label.hasPrefix("Short Version, "), shortVersionCard.label)
    XCTAssertTrue(shortVersionCard.label.hasSuffix(" minutes"), shortVersionCard.label)
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait(until: { card("start").hasFocus }, upTo: 5), "Right did not return to Start")
    settle(card("start"))
    XCTAssertTrue(pressLeftUntilTheShortVersionHasFocus(), "Left did not reach the Short Version again; focus \(app.focusedLabels())")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { abs(seconds() - 2796) < 6 }, upTo: 20), "the Short Version did not start at liftoff")
    XCTAssertTrue(wait(until: { !anyCard.exists && !shortVersionCard.exists }, upTo: 15), "the panel stayed open")
  }

  /// Measured before any card has focus, because a card in focus grows.
  private func assertTheCardsAreFortyApartAndThreeHundredTwentyByOneHundredSixtyEight() {
    XCTAssertTrue(shortVersionCard.exists, "no Short Version card")
    let frames = [shortVersionCard, card("start"), card("liftoff")].map(\.frame)
    XCTAssertEqual([frames[1].minX - frames[0].maxX, frames[2].minX - frames[1].maxX], [40, 40], "\(frames)")
    XCTAssertEqual(frames[0].size, CGSize(width: 320, height: 168), "the size of a card")
    XCTAssertEqual(frames[0].minX, 80, accuracy: 1, "the row does not start at the left margin")
  }

  /// The value once it has read the same `reads` times in a row, which says an animation has finished.
  private func steadyValue<T: Equatable>(of read: () -> T, reads: Int, upTo limit: TimeInterval = 10) -> T? {
    var last: T?
    var steady = 0
    let found = wait(until: {
      let value = read()
      steady = value == last ? steady + 1 : 0
      last = value
      return steady >= reads
    }, upTo: limit)
    return found ? last : nil
  }

  /// No card has focus yet, because a card in focus grows.
  private func settledTop(of element: XCUIElement) -> CGFloat? {
    steadyValue(of: { element.frame.minY }, reads: 5)
  }

  /// A card grows while it takes focus, and a press sent before it has stopped is lost.
  private func settle(_ element: XCUIElement) {
    _ = steadyValue(of: { element.frame }, reads: 3, upTo: 3)
  }

  private func openThePanelAndMeasure(_ tab: XCUIElement) throws -> CGFloat {
    for _ in 0 ..< 3 where !app.openPanel.exists {
      app.waitForFocus()
      XCUIRemote.shared.press(.down)
      _ = app.openPanel.appears(within: 4)
    }
    XCTAssertTrue(app.openPanel.exists, "the panel did not open")
    for _ in 0 ..< 3 where !tab.exists {
      app.waitForFocusInPanel()
      XCUIRemote.shared.press(.right)
      _ = tab.appears(within: 3)
    }
    XCTAssertTrue(tab.exists, "the panel did not show \(tab)")
    return try XCTUnwrap(settledTop(of: tab), "\(tab) never stopped moving")
  }

  private func closeThePanel() {
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(wait(until: { !app.openPanel.exists }, upTo: 5), "Back left the panel open")
    app.waitForFocus()
    waitForTheBarToHide()
  }

  /// AVKit sizes a tab from the hosting view's fitting size, which includes a bottom inset left over from the last time the panel closed.
  func testTheLabelNamesTheDownThatOpensThePanelTheCardsAreFortyApartAndASecondOpeningKeepsEachTabsHeight() async throws {
    try await play("sample-1", scenario: "past-launch")
    assertTheLabelNamesThePressThatOpensThePanel()
    assertTheCardsAreFortyApartAndThreeHundredTwentyByOneHundredSixtyEight()
    for (index, tab) in [shortVersionCard, videosTab].enumerated() {
      if index > 0 { closeThePanel() }
      let first = try openThePanelAndMeasure(tab)
      closeThePanel()
      let second = try openThePanelAndMeasure(tab)
      XCTAssertEqual(second, first, "the second opening put \(tab) \(first - second) points off the first")
    }
  }

  private func seconds() -> Double {
    Double(position.value as? String ?? "") ?? 0
  }
}
