import XCTest

@MainActor
final class TogetherPageTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var page: XCUIElement { app.descendants(matching: .any)["togetherScreen"] }
  private var card: XCUIElement { app.buttons["launchTogether"] }
  private var start: XCUIElement { app.buttons["start"] }
  private var readout: XCUIElement { app.otherElements["multiviewState"] }
  private var togetherReadout: XCUIElement { app.otherElements["togetherState"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private var ids: [String] = []

  private func still(_ index: Int) -> XCUIElement { app.buttons[ids[index]] }

  private var chosenCount: Int { ids.filter { app.buttons[$0].label.contains("chosen, ") }.count }

  private var stills: [XCUIElement] {
    app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'sample-'")).allElementsBoundByIndex
      .filter { $0.frame.minX >= 0 && $0.frame.width > 100 }
  }

  private var clocks: [Double] {
    let value = (togetherReadout.value as? String) ?? ""
    guard let list = value.split(separator: " ").first(where: { $0.hasPrefix("clocks=") })?.dropFirst("clocks=".count)
    else { return [] }
    return list.split(separator: ",").compactMap { $0.split(separator: ":").last.flatMap { Double($0) } }
  }

  private func openPage(extra: [String] = []) async throws {
    try await DevServer.control(["scenario": "years"])
    app.launchArguments += extra
    app.launch()
    XCTAssertTrue(gallery.appears(within: 20), "the Gallery did not appear")
    XCTAssertTrue(card.appears(within: 10), "the Launch Together card is missing")
    app.waitForFocus()
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { self.card.hasFocus }, upTo: 5), "Down did not reach the card")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(page.appears(within: 10), "the page did not open")
    XCTAssertTrue(wait(until: { self.stills.first?.hasFocus ?? false }, upTo: 10), "the first still has no focus")
    ids = stills.prefix(6).map(\.identifier)
  }

  private func focusStart(from presses: Int = 6) {
    for _ in 0 ..< presses where !start.hasFocus {
      XCUIRemote.shared.press(.right)
      _ = wait(until: { self.start.hasFocus }, upTo: 1.5)
    }
  }

  func testChoosingTwoAndPressingStartLinesThemUpAndBackReturnsToThePageThenTheCard() async throws {
    try await openPage()
    let first = still(0), second = still(1), third = still(2)
    XCTAssertEqual(second.frame.width, 410, accuracy: 2)
    XCTAssertEqual(third.frame.minX - second.frame.minX, 450, accuracy: 2, "the stills are not three across")
    XCTAssertEqual(third.frame.minY, second.frame.minY, accuracy: 2)
    XCTAssertEqual(start.frame.minX, 1450 + 24, accuracy: 12, "the list is not at 1450")
    XCTAssertTrue(start.isEnabled, "Start is off with the ready-made pair")

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { first.label.hasSuffix("chosen, 1 of 4") }, upTo: 5), first.label)
    XCTAssertFalse(start.isEnabled, "Start is on with one chosen")
    XCUIRemote.shared.press(.right)
    XCTAssertTrue(wait(until: { second.hasFocus }, upTo: 5))
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait(until: { second.label.hasSuffix("chosen, 2 of 4") }, upTo: 5), second.label)
    focusStart()
    XCTAssertTrue(start.hasFocus, "Right did not reach Start")
    XCUIRemote.shared.press(.select)

    XCTAssertTrue(readout.appears(within: 20), "the pictures did not open")
    XCTAssertTrue(wait(until: { self.clocks.count == 2 }, upTo: 40), "the clocks did not show")
    let gap = abs(clocks[0] - clocks[1])
    XCTAssertLessThan(gap, 0.5, "the two clocks are \(gap) seconds apart")

    XCUIRemote.shared.press(.menu)
    if !page.appears(within: 3) { XCUIRemote.shared.press(.menu) }
    XCTAssertTrue(page.appears(within: 10), "Back did not return to the page")
    XCTAssertTrue(wait(until: { self.start.hasFocus }, upTo: 10), "focus did not return to Start")
    XCTAssertTrue(first.label.hasSuffix("chosen, 1 of 4"), "the first choice was lost")
    XCTAssertTrue(second.label.hasSuffix("chosen, 2 of 4"), "the second choice was lost")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(gallery.appears(within: 10), "Back did not return to the Gallery")
    XCTAssertTrue(wait(until: { self.card.hasFocus }, upTo: 10), "focus did not return to the card")
  }

  func testTheReadyMadePairStartsAtOnceWithPlayPause() async throws {
    try await openPage()
    XCTAssertTrue(start.isEnabled, "Start is off with the ready-made pair")

    XCUIRemote.shared.press(.playPause)

    XCTAssertTrue(readout.appears(within: 20), "Play/Pause did not start the pair")
    XCTAssertTrue(wait(until: { self.clocks.count == 2 }, upTo: 40), "the clocks did not show")
  }

  func testRightFromAStillBelowTheListReachesStartAndLeftReturns() async throws {
    try await openPage()
    var presses = 0
    while presses < 70, !focusedStillIsBelowTheList {
      XCUIRemote.shared.press(.down)
      app.waitForFocus()
      presses += 1
    }
    let from = focusedStill.identifier
    XCTAssertTrue(focusedStillIsBelowTheList, "no still below the list took focus in \(presses) presses")

    focusStart()

    XCTAssertTrue(start.hasFocus, "Right from \(from) did not reach Start")
    XCUIRemote.shared.press(.left)
    XCTAssertTrue(wait(until: { self.focusedStill.exists }, upTo: 5), "Left did not return to a still")
  }

  private var focusedStill: XCUIElement {
    app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'sample-' AND hasFocus == true")).firstMatch
  }

  private var focusedStillIsBelowTheList: Bool {
    focusedStill.exists && focusedStill.frame.minY > start.frame.maxY
  }

  func testAFifthPressChoosesNothing() async throws {
    try await openPage()
    let moves: [XCUIRemote.Button] = [.right, .right, .down, .left]
    for (index, move) in moves.enumerated() {
      XCUIRemote.shared.press(.select)
      XCTAssertTrue(wait(until: { self.chosenCount == index + 1 }, upTo: 5), "\(ids.map { self.app.buttons[$0].label })")
      XCUIRemote.shared.press(move)
      app.waitForFocus()
    }

    XCUIRemote.shared.press(.select)

    XCTAssertFalse(wait(until: { self.chosenCount > 4 }, upTo: 2), "a fifth launch was chosen")
    XCTAssertEqual(chosenCount, 4)
    XCTAssertFalse(still(4).label.contains("chosen, "), "the fifth press chose the still")
  }

  func testTheLargestTextShowsTwoAcrossAndKeepsStartOnScreen() async throws {
    try await openPage(extra: ["-AATTextSize", "largest"])
    let second = still(1), third = still(2), fourth = still(3)
    XCTAssertEqual(fourth.frame.minX - third.frame.minX, 450, accuracy: 2)
    XCTAssertGreaterThan(third.frame.minY, second.frame.minY + 100, "a third still is on the first row")
    XCTAssertTrue(start.exists)
    XCTAssertGreaterThanOrEqual(start.frame.minY, 0)
    XCTAssertLessThanOrEqual(start.frame.maxY, 1080, "Start is off the screen")
  }

  private func assertTheListKeepsItsHeightFromZeroToFourChosen(
    moves: [XCUIRemote.Button], extra: [String] = []
  ) async throws {
    try await openPage(extra: extra)
    let height = start.frame.minY
    XCTAssertGreaterThan(height, 0)
    for (index, move) in moves.enumerated() {
      XCUIRemote.shared.press(.select)
      XCTAssertTrue(wait(until: { self.chosenCount == index + 1 }, upTo: 5), "choice \(index + 1) did not show")
      XCTAssertEqual(start.frame.minY, height, accuracy: 2, "Start moved with \(index + 1) chosen")
      XCUIRemote.shared.press(move)
      app.waitForFocus()
    }
  }

  func testTheListKeepsItsHeightFromZeroToFourChosen() async throws {
    try await assertTheListKeepsItsHeightFromZeroToFourChosen(moves: [.right, .right, .down, .left])
  }

  func testTheListKeepsItsHeightAtTheLargestTextToo() async throws {
    try await assertTheListKeepsItsHeightFromZeroToFourChosen(
      moves: [.right, .down, .left, .up], extra: ["-AATTextSize", "largest"]
    )
  }
}
