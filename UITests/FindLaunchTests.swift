import XCTest

@MainActor
final class FindLaunchTests: XCTestCase {
  private let app = XCUIApplication()
  private let calendar = Calendar.current
  private var allVideos: XCUIElement { app.descendants(matching: .any)["allVideosScreen"] }
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private func item(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }
  private func still(_ id: String) -> XCUIElement { app.buttons[id] }
  private func word(_ menu: String) -> String { item(menu).value as? String ?? "" }

  private func isFocused(_ id: String) -> Bool { item(id).hasFocusInside }
  private var count: String { item("launchCount").label }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES", "-AATShowsVideos", "YES"]
  }

  private func openAllVideos(scenario: String = "years", extra: [String] = []) async throws {
    try await DevServer.control(["scenario": scenario])
    app.launchArguments += extra
    app.launch()
    XCTAssertTrue(still("sample-1").appears(within: 20), "the first still did not appear")
    XCTAssertTrue(app.focusAllVideosCard(), "the All Videos card did not get focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(allVideos.appears(within: 10), "All Videos did not open")
    XCTAssertTrue(eventually(5) { self.still("sample-1").hasFocus }, "the first still has no focus")
  }

  private func press(_ button: XCUIRemote.Button, times: Int = 1) {
    for _ in 0 ..< times { XCUIRemote.shared.press(button) }
  }

  private func focusMenu(_ id: String) {
    press(.up)
    XCTAssertTrue(eventually(5) { self.isFocused("menu-rocket") }, "Up did not reach All Rockets")
    press(.right, times: ["menu-rocket", "menu-site", "menu-year"].firstIndex(of: id) ?? 0)
    XCTAssertTrue(eventually(5) { self.isFocused(id) }, "\(id) did not get focus")
  }

  private func isOnScreen(_ element: XCUIElement) -> Bool {
    element.exists && element.frame.minY >= 0 && element.frame.maxY <= 1080
  }

  private func choice(_ words: String) -> XCUIElement {
    app.cells.containing(NSPredicate(format: "label == %@", words)).firstMatch
  }

  private func choose(_ words: String, in menu: String) {
    XCTAssertTrue(isFocused(menu), "\(menu) has no focus")
    press(.select)
    XCTAssertTrue(choice(words).appears(within: 5), "\(words) is not on offer in \(menu)")
    for _ in 0 ..< 24 where !choice(words).hasFocus { press(.down) }
    for _ in 0 ..< 24 where !choice(words).hasFocus { press(.up) }
    XCTAssertTrue(choice(words).hasFocus, "\(words) did not get focus")
    press(.select)
    XCTAssertTrue(choice(words).vanishes(within: 5), "the menu did not close")
    XCTAssertTrue(eventually(5) { self.isFocused(menu) }, "focus left \(menu)")
  }

  private struct Item {
    let id: String
    let date: Date
    let kind: String
    let rocket: String?
  }

  private func listing() async throws -> [Item] {
    try await DevServer.control(["scenario": "years"])
    let manifest = try await DevServer.manifest()
    let launches = try XCTUnwrap(manifest["launches"] as? [[String: Any]])
    let rockets = Dictionary(uniqueKeysWithValues: launches.compactMap { launch in
      (launch["id"] as? String).flatMap { id in (launch["rocket"] as? String).map { (id, $0) } }
    })
    let formatter = ISO8601DateFormatter()
    return try XCTUnwrap(manifest["videos"] as? [[String: Any]]).compactMap { video in
      guard let id = video["id"] as? String, let text = video["date"] as? String, let date = formatter.date(from: text),
            let kind = video["kind"] as? String, video["state"] as? String != "upcoming"
      else { return nil }
      let rocket = (video["launchId"] as? String).flatMap { rockets[$0] }
      return Item(id: id, date: date, kind: kind, rocket: rocket)
    }
  }

  private func headings() -> [String] {
    app.staticTexts.allElementsBoundByIndex.map(\.label)
  }

  func testThePageOpensOnRecentWithItsNumberFromTheDatesAndTheFirstStillInFocus() async throws {
    let items = try await listing()
    let now = Date()
    let yearStart = try XCTUnwrap(calendar.dateInterval(of: .year, for: now)).start
    let ninety = try XCTUnwrap(calendar.date(byAdding: .day, value: -90, to: now))
    let start = min(yearStart, calendar.startOfDay(for: ninety))
    let expected = items.filter { $0.date >= start }.count
    try await openAllVideos()
    XCTAssertEqual(word("menu-year"), "Recent")
    XCTAssertEqual(word("menu-rocket"), "All Rockets")
    XCTAssertEqual(word("menu-site"), "All Landing Sites")
    XCTAssertEqual(count, "\(expected) videos")
    XCTAssertTrue(still("sample-1").hasFocus)
  }

  func testAYearTwoYearsBackNarrowsThePageAndAllYearsBringsEverythingBack() async throws {
    let items = try await listing()
    let year = calendar.component(.year, from: Date()) - 2
    let inYear = items.filter { calendar.component(.year, from: $0.date) == year }.sorted { $0.date > $1.date }
    try await openAllVideos()
    focusMenu("menu-year")
    choose(String(year), in: "menu-year")
    XCTAssertEqual(count, "\(inYear.count) videos")
    XCTAssertEqual(word("menu-year"), String(year))
    XCTAssertTrue(headings().contains { $0.hasSuffix(String(year)) && $0.count > 4 }, "no month heading of \(year)")

    press(.down)
    let first = try XCTUnwrap(inYear.first).id
    XCTAssertTrue(eventually(5) { self.still(first).hasFocus }, "Down did not reach the first still of \(year)")
    let frame = still(first).frame
    XCTAssertTrue(frame.minY >= 0 && frame.maxY <= 1080, "the first still is off the screen: \(frame)")

    focusMenu("menu-year")
    choose("All Years", in: "menu-year")
    XCTAssertEqual(count, "\(items.count) videos")
  }

  func testUpFromTheFirstStillReachesAllRocketsAndDownReturnsToTheStill() async throws {
    try await openAllVideos()
    press(.up)
    XCTAssertTrue(eventually(5) { self.isFocused("menu-rocket") }, "Up did not reach All Rockets")
    press(.down)
    XCTAssertTrue(eventually(5) { self.still("sample-1").hasFocus }, "Down did not return to the first still")
  }

  func testTheTitleSitsAtTheTopAndTheMenusStartAtTheLeftWhereTheTogetherPagesPutThem() async throws {
    try await openAllVideos()

    let title = item("allVideosTitle").frame
    let rocket = item("menu-rocket").frame
    XCTAssertEqual(title.minX, 80, accuracy: 2, "the title is not at the left margin")
    XCTAssertEqual(title.minY, 60, accuracy: 6, "the title is not 60 from the top")
    XCTAssertEqual(rocket.minX, 80, accuracy: 2, "the menus do not start at the left margin")
    XCTAssertEqual(rocket.minY, 172, accuracy: 8, "the menus are not at 172")
    XCTAssertFalse(item("filterBroadcasts").exists, "a filter button is on the page")
  }

  func testChoosingStarshipShowsItsLaunchesByYearAndTheSiteMenuHoldsOnlyTheTower() async throws {
    let items = try await listing()
    let ships = items.filter { $0.rocket == "starship" && $0.kind == "broadcast" }
    try await openAllVideos()
    focusMenu("menu-rocket")
    choose("Starship", in: "menu-rocket")
    XCTAssertEqual(count, "\(ships.count) launches")
    XCTAssertEqual(word("menu-rocket"), "Starship")
    XCTAssertTrue(headings().contains { $0.range(of: "^[0-9]{4}$", options: .regularExpression) != nil }, "no year heading")

    press(.right)
    XCTAssertTrue(isFocused("menu-site"), "Right did not reach the site menu")
    press(.select)
    XCTAssertTrue(choice("Launch Tower").appears(within: 5), "Launch Tower is missing")
    XCTAssertTrue(choice("All Landing Sites").exists)
    XCTAssertFalse(choice("Drone Ship").exists)
    XCTAssertFalse(choice("On Land").exists)
    press(.menu)
    XCTAssertTrue(choice("Launch Tower").vanishes(within: 5))
  }

  func testPlayingAStillThenBackReturnsToItAndTheNarrowingStaysUntilTheGallery() async throws {
    let items = try await listing()
    let first = try XCTUnwrap(items.filter { $0.rocket == "starship" && $0.kind == "broadcast" }.max { $0.date < $1.date }).id
    try await openAllVideos()
    focusMenu("menu-rocket")
    choose("Starship", in: "menu-rocket")
    press(.down)
    XCTAssertTrue(eventually(5) { self.still(first).hasFocus }, "Down did not reach the first launch")
    press(.select)
    XCTAssertTrue(app.otherElements["playerPosition"].appears(within: 20), "the video did not play")
    XCTAssertTrue(app.otherElements["Media Controls"].vanishes(within: 20), "the transport bar stayed up")
    app.dismissTheOffer()
    press(.menu)
    XCTAssertTrue(allVideos.appears(within: 10), "Back did not return to All Videos")
    XCTAssertTrue(eventually(10) { self.still(first).hasFocus }, "focus is not on \(first)")
    XCTAssertEqual(word("menu-rocket"), "Starship")

    press(.menu)
    XCTAssertTrue(gallery.appears(within: 10), "Back did not reach the Gallery")
    XCTAssertTrue(eventually(5) { self.app.buttons["allVideos"].hasFocus }, "focus is not on the All Videos card")
    press(.select)
    XCTAssertTrue(allVideos.appears(within: 10), "All Videos did not open again")
    XCTAssertEqual(word("menu-rocket"), "All Rockets")
    XCTAssertEqual(word("menu-year"), "Recent")
  }

  func testBackFromFarDownGoesToTheYearMenuAtTheTopThenToTheGallery() async throws {
    try await openAllVideos()
    press(.down, times: 8)
    XCTAssertFalse(isOnScreen(still("sample-1")), "the page did not scroll")
    press(.menu)
    XCTAssertTrue(eventually(10) { self.isFocused("menu-year") }, "Back did not reach the Year menu")
    XCTAssertTrue(isOnScreen(still("sample-1")), "the page is not at the top")
    press(.menu)
    XCTAssertTrue(gallery.appears(within: 10), "Back did not reach the Gallery")
    XCTAssertTrue(eventually(5) { self.app.buttons["allVideos"].hasFocus }, "focus is not on the All Videos card")
  }

  func testBackWithAMenuOpenClosesItAndChangesNothing() async throws {
    try await openAllVideos()
    let before = count
    focusMenu("menu-year")
    press(.select)
    XCTAssertTrue(choice("All Years").appears(within: 5), "the menu did not open")
    press(.menu)
    XCTAssertTrue(choice("All Years").vanishes(within: 5), "Back did not close the menu")
    XCTAssertTrue(allVideos.exists, "Back left the page")
    XCTAssertTrue(eventually(5) { self.isFocused("menu-year") }, "focus left the menu button")
    XCTAssertEqual(count, before)
    XCTAssertEqual(word("menu-year"), "Recent")
  }

  func testAnOlderManifestWithNeitherFieldHasNoRocketOrSiteMenu() async throws {
    try await openAllVideos(scenario: "large")
    XCTAssertFalse(item("menu-rocket").exists, "the rocket menu is there")
    XCTAssertFalse(item("menu-site").exists, "the site menu is there")
  }

  func testAtTheLargestTextEveryButtonAndChoiceLiesInsideTheSafeArea() async throws {
    try await openAllVideos(extra: ["-AATTextSize", "largest"])
    let inside = { (frame: CGRect, what: String) in
      XCTAssertGreaterThanOrEqual(frame.minX, 79.5, "\(what) \(frame)")
      XCTAssertLessThanOrEqual(frame.maxX, 1840.5, "\(what) \(frame)")
      XCTAssertGreaterThanOrEqual(frame.minY, 59.5, "\(what) \(frame)")
      XCTAssertLessThanOrEqual(frame.maxY, 1020.5, "\(what) \(frame)")
    }
    for id in ["menu-rocket", "menu-site", "menu-year"] {
      XCTAssertTrue(item(id).exists, "\(id) is missing")
      XCTAssertGreaterThan(item(id).frame.minY, item("launchCount").frame.maxY - 1, "\(id) is not under the title")
    }
    press(.up)
    XCTAssertTrue(eventually(5) { self.isFocused("menu-rocket") }, "Up did not reach the first menu")
    for id in ["menu-rocket", "menu-site", "menu-year"] {
      for _ in 0 ..< 3 where !isFocused(id) { press(.right) }
      XCTAssertTrue(eventually(5) { self.isFocused(id) }, "\(id) has no focus")
      inside(item(id).frame, id)
      press(.select)
      let first = app.cells.firstMatch
      XCTAssertTrue(first.appears(within: 5), "\(id) did not open")
      for menuItem in app.cells.allElementsBoundByIndex { inside(menuItem.frame, "a choice of \(id)") }
      press(.menu)
      XCTAssertTrue(first.vanishes(within: 5))
      XCTAssertTrue(eventually(5) { self.isFocused(id) }, "focus did not return to \(id)")
    }
  }

  func testTheListGrowingWhileAStillIsInFocusKeepsFocusOnItAndChangesTheNumberAndTheMenus() async throws {
    try await openAllVideos(scenario: "nothing-live")
    let before = count
    XCTAssertFalse(item("menu-rocket").exists, "the rocket menu is there before the history")
    press(.down, times: 2)
    let focused = focusedButtonID(in: app)
    XCTAssertFalse(focused.isEmpty, "no still has focus")
    try await DevServer.control(["scenario": "two-lists"])
    XCTAssertTrue(eventually(40) { self.item("menu-year").exists }, "the page did not grow")
    XCTAssertNotEqual(count, before)
    XCTAssertTrue(item("menu-rocket").exists, "the Rocket menu did not come")
    XCTAssertTrue(still(focused).hasFocus, "focus left \(focused)")
    XCTAssertTrue(isOnScreen(still(focused)), "\(focused) left the screen")
    XCTAssertEqual(word("menu-rocket"), "All Rockets")
  }
}
