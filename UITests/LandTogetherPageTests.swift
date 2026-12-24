import XCTest

@MainActor
final class LandTogetherPageTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private func item(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }
  private var gallery: XCUIElement { item("gallery") }
  private var page: XCUIElement { item("togetherScreen") }
  private var card: XCUIElement { app.buttons["landTogether"] }
  private var start: XCUIElement { app.buttons["start"] }
  private var count: String { item("launchCount").label }
  private var readout: XCUIElement { app.otherElements["multiviewState"] }
  private var togetherReadout: XCUIElement { app.otherElements["togetherState"] }
  private var sharedClock: XCUIElement { item("sharedClock") }
  private var controlsAreOpen: Bool { ((readout.value as? String) ?? "").contains("controls=open") }

  private func still(_ id: String) -> XCUIElement { app.buttons[id] }
  private func word(_ menu: String) -> String { item(menu).value as? String ?? "" }
  private func isFocused(_ id: String) -> Bool { item(id).hasFocusInside }

  private var stills: [XCUIElement] {
    app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'sample-'")).allElementsBoundByIndex
      .filter { $0.frame.minX >= 0 && $0.frame.width > 100 }
  }

  private var chosenRows: [String] {
    app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'chosen-'")).allElementsBoundByIndex.map(\.identifier)
  }

  private var clocks: [Double] {
    let value = (togetherReadout.value as? String) ?? ""
    guard let list = value.split(separator: " ").first(where: { $0.hasPrefix("clocks=") })?.dropFirst("clocks=".count)
    else { return [] }
    return list.split(separator: ",").compactMap { $0.split(separator: ":").last.flatMap { Double($0) } }
  }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func openGallery(extra: [String] = []) async throws {
    try await DevServer.control(["scenario": "landings"])
    app.launchArguments += extra
    app.launch()
    XCTAssertTrue(gallery.appears(within: 20), "the Gallery did not appear")
    XCTAssertTrue(card.appears(within: 10), "the Land Together card is missing")
    app.waitForFocus()
  }

  private func focusTheCard() {
    XCUIRemote.shared.press(.down)
    for _ in 0 ..< 3 where !wait(until: { self.card.hasFocus }, upTo: 2) { XCUIRemote.shared.press(.right) }
    XCTAssertTrue(card.hasFocus, "focus did not reach the Land Together card")
  }

  private func openPage(extra: [String] = []) async throws {
    try await openGallery(extra: extra)
    focusTheCard()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(page.appears(within: 10), "the page did not open")
    XCTAssertTrue(wait(until: { self.still("sample-1").hasFocus }, upTo: 10), "the first still has no focus")
  }

  private func focusKindMenu() {
    XCUIRemote.shared.press(.up)
    for _ in 0 ..< 4 where !wait(until: { self.isFocused("menu-kind") }, upTo: 1.5) { XCUIRemote.shared.press(.left) }
    XCTAssertTrue(wait(until: { self.isFocused("menu-kind") }, upTo: 5), "Up did not reach the kind menu")
  }

  private func choice(_ words: String) -> XCUIElement {
    app.cells.containing(NSPredicate(format: "label == %@", words)).firstMatch
  }

  private func chooseKind(_ words: String) {
    focusKindMenu()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(choice(words).appears(within: 5), "\(words) is not on offer")
    for _ in 0 ..< 4 where !choice(words).hasFocus { XCUIRemote.shared.press(.down) }
    for _ in 0 ..< 4 where !choice(words).hasFocus { XCUIRemote.shared.press(.up) }
    XCTAssertTrue(choice(words).hasFocus, "\(words) did not get focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(choice(words).vanishes(within: 5), "the menu did not close")
    XCTAssertTrue(wait(until: { self.isFocused("menu-kind") }, upTo: 5), "focus left the kind menu")
  }

  private func chooseFirst(_ number: Int) {
    for index in 0 ..< number {
      XCUIRemote.shared.press(.select)
      XCTAssertTrue(
        wait(until: { self.stills.filter { $0.label.contains("chosen, ") }.count == index + 1 }, upTo: 5),
        "choice \(index + 1) did not show"
      )
      if index < number - 1 { XCUIRemote.shared.press(.right) }
    }
  }

  private func backToTheStills() {
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { self.stills.contains { $0.hasFocus } }, upTo: 5), "Down did not return to the stills")
  }

  func testTheCardOpensBoosterLandingsAndBackReturnsToIt() async throws {
    try await openPage()

    XCTAssertEqual(count, "4 landings")
    XCTAssertEqual(word("menu-kind"), "Booster Landings")
    XCTAssertTrue(item("menu-rocket").exists, "boosters lack the rocket menu")
    XCTAssertTrue(item("menu-site").exists, "boosters lack the landing site menu")
    XCTAssertTrue(still("sample-1").label.contains("Booster Catch, "), still("sample-1").label)
    XCTAssertTrue(still("sample-5").label.contains("Booster Landing, "), still("sample-5").label)
    XCTAssertFalse(still("sample-4").exists, "a launch with no booster landing is offered")

    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(gallery.appears(within: 10), "Back did not return to the Gallery")
    XCTAssertTrue(wait(until: { self.card.hasFocus }, upTo: 10), "focus did not return to the Land Together card")
  }

  func testTheFourMenusStayLeftOfTheListAtTheLargestText() async throws {
    try await openPage(extra: ["-AATTextSize", "largest"])

    for id in ["menu-kind", "menu-rocket", "menu-site", "menu-year"] {
      let frame = item(id).frame
      XCTAssertGreaterThanOrEqual(frame.minX, 0, "\(id) runs off the left edge: \(frame)")
      XCTAssertLessThanOrEqual(frame.maxX, 1450, "\(id) reaches the list: \(frame)")
    }
  }

  func testShipLandingsLeavesTheKindAndYearMenusAndHeadsEachYear() async throws {
    try await openPage()

    chooseKind("Ship Landings")

    XCTAssertEqual(count, "4 landings")
    XCTAssertEqual(word("menu-kind"), "Ship Landings")
    XCTAssertEqual(word("menu-year"), "All Years")
    XCTAssertFalse(item("menu-rocket").exists, "ships keep the rocket menu")
    XCTAssertFalse(item("menu-site").exists, "ships keep the landing site menu")
    XCTAssertTrue(still("sample-4").appears(within: 5), "the ship-only launch is missing")
    XCTAssertTrue(still("sample-7").exists, "a Starship with both kinds is missing")
    XCTAssertTrue(wait(until: { self.still("sample-1").label.contains("Ship Catch, ") }, upTo: 5), still("sample-1").label)
    XCTAssertTrue(still("sample-4").label.contains("Ship Splashdown, "), still("sample-4").label)
    XCTAssertFalse(still("sample-5").exists, "a booster-only launch is on the ships page")
    let heading = app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH 'month-' AND label MATCHES '[0-9]{4}'"))
    XCTAssertGreaterThan(heading.count, 0, "ships have no year heading")
  }

  func testTheAnnouncementsEffectIsThatLaunchesWithoutTheNewKindLeaveTheList() async throws {
    try await openPage()
    chooseFirst(3)
    XCTAssertTrue(wait(until: { self.chosenRows.count == 3 }, upTo: 5), "\(chosenRows)")
    XCTAssertEqual(chosenRows, ["chosen-sample-1", "chosen-sample-3", "chosen-sample-5"])

    chooseKind("Ship Landings")

    XCTAssertTrue(isFocused("menu-kind"), "focus left the kind menu when the list was rebuilt")
    XCTAssertGreaterThan(item("launchCount").frame.minY, 0, "the page did not stay at the top")
    XCTAssertTrue(wait(until: { self.chosenRows.count == 2 }, upTo: 5), "the Falcon 9 stayed: \(chosenRows)")
    XCTAssertEqual(chosenRows, ["chosen-sample-1", "chosen-sample-3"])
    XCTAssertTrue(still("sample-1").label.hasSuffix("chosen, 1 of 4"), still("sample-1").label)
    XCTAssertTrue(still("sample-3").label.hasSuffix("chosen, 2 of 4"), still("sample-3").label)

    chooseKind("Booster Landings")
    XCTAssertEqual(chosenRows, ["chosen-sample-1", "chosen-sample-3"], "going back dropped launches that have both")
  }

  func testStartOpensThePicturesLandingTogetherAndBackReturnsTwiceToTheCard() async throws {
    try await openPage(extra: ["-AATVoiceOver", "YES"])
    chooseKind("Ship Landings")
    backToTheStills()
    chooseFirst(2)
    XCTAssertTrue(start.isEnabled, "Start is off with two chosen")
    XCUIRemote.shared.press(.right)
    for _ in 0 ..< 6 where !start.hasFocus {
      XCUIRemote.shared.press(.right)
      _ = wait(until: { self.start.hasFocus }, upTo: 1.5)
    }
    XCTAssertTrue(start.hasFocus, "Right did not reach Start")
    XCUIRemote.shared.press(.select)

    XCTAssertTrue(readout.appears(within: 20), "the pictures did not open")
    XCTAssertTrue(wait(until: { self.clocks.count == 2 }, upTo: 40), "the clocks did not show")
    if controlsAreOpen { XCUIRemote.shared.press(.menu) }
    XCTAssertTrue(wait(until: { !self.controlsAreOpen }, upTo: 5), "the controls did not close")
    XCTAssertTrue(sharedClock.appears(within: 20), "the shared clock did not show")
    XCTAssertTrue(wait(until: { (self.sharedClock.value as? String ?? "").hasPrefix("Landing in") }, upTo: 30))
    XCTAssertEqual(sharedClock.label, "Landing clock")
    let gap = abs(clocks[0] - clocks[1])
    XCTAssertLessThan(gap, 0.5, "the two clocks are \(gap) seconds apart")
    XCTAssertTrue(clocks.allSatisfy { $0 < 0 }, "the pictures are not before their landings: \(clocks)")

    XCUIRemote.shared.press(.menu)
    if !page.appears(within: 3) { XCUIRemote.shared.press(.menu) }
    XCTAssertTrue(page.appears(within: 10), "Back did not return to the page")
    XCTAssertTrue(wait(until: { self.start.hasFocus }, upTo: 10), "focus did not return to Start")
    XCTAssertEqual(chosenRows, ["chosen-sample-1", "chosen-sample-3"], "the choices were lost")
    XCTAssertEqual(word("menu-kind"), "Ship Landings", "the kind was lost")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(wait(until: { self.stills.first?.hasFocus ?? false }, upTo: 5) || gallery.appears(within: 5))
    if !gallery.exists { XCUIRemote.shared.press(.menu) }
    XCTAssertTrue(gallery.appears(within: 10), "Back did not return to the Gallery")
    XCTAssertTrue(wait(until: { self.card.hasFocus }, upTo: 10), "focus did not return to the Land Together card")
  }

  func testTheReadyMadePairStartsAtOnceWithPlayPause() async throws {
    try await openPage()
    XCTAssertTrue(start.isEnabled, "Start is off with the ready-made pair")

    XCUIRemote.shared.press(.playPause)

    XCTAssertTrue(readout.appears(within: 20), "Play/Pause did not start the pair")
    XCTAssertTrue(wait(until: { self.clocks.count == 2 }, upTo: 40), "the clocks did not show")
    XCTAssertTrue(clocks.allSatisfy { $0 < 0 }, "the pictures are not before their landings: \(clocks)")
  }
}
