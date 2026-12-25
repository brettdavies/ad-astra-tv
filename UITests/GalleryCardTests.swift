import XCTest

@MainActor
final class GalleryCardTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var hero: XCUIElement { app.descendants(matching: .any)["galleryHero"] }
  private var card: XCUIElement { app.buttons["allVideos"] }
  private var togetherCard: XCUIElement { app.buttons["launchTogether"] }
  private var landCard: XCUIElement { app.buttons["landTogether"] }
  private var anyCardHasFocus: Bool { togetherCard.hasFocus || card.hasFocus }
  private var allVideos: XCUIElement { app.descendants(matching: .any)["allVideosScreen"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func openGallery() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15), "the Gallery did not appear")
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 10), "the first still did not appear")
    XCTAssertTrue(wait(until: { self.app.buttons["sample-1"].hasFocus }, upTo: 5), "the first still did not get focus")
  }

  private func goRight(_ times: Int, toReach id: String) {
    for _ in 0 ..< times { XCUIRemote.shared.press(.right) }
    XCTAssertTrue(wait(until: { self.app.buttons[id].hasFocus }, upTo: 5), "\(id) did not get focus")
  }

  func testTheCardsSitUnderTheRowLaunchTogetherAtTheLeftMarginAndAllVideosNextToIt() async throws {
    try await openGallery()

    let first = togetherCard.frame
    XCTAssertEqual(first.minX, 80, accuracy: 2, "Launch Together is not at the left margin")
    XCTAssertEqual(togetherCard.label, "Launch Together, 2 to 4 launches, lifting off at once")
    let frame = card.frame
    XCTAssertEqual(frame.minX, 680, accuracy: 2, "All Videos is not next to Launch Together")
    XCTAssertEqual(frame.minY, first.minY, accuracy: 2, "the cards are not in one line")
    XCTAssertEqual(frame.minY, 888, accuracy: 2, "the card does not start at 888")
    XCTAssertEqual(frame.width, 560, accuracy: 2, "the card is not 560 wide")
    XCTAssertEqual(frame.height, 132, accuracy: 2, "the card is not 132 high")
    XCTAssertEqual(app.buttons["sample-3"].frame.minY, 572, accuracy: 2, "the stills do not start at 572")
    XCTAssertLessThan(app.buttons["sample-3"].frame.maxY, frame.minY, "a still reaches the card")
    XCTAssertEqual(card.label, "All Videos, by rocket, landing site, and year")
  }

  func testWhereLaunchesShareALandingKindThreeCardsSitInOneLine() async throws {
    try await DevServer.control(["scenario": "landings"])
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15), "the Gallery did not appear")
    XCTAssertTrue(landCard.appears(within: 10), "Land Together has no card")

    XCTAssertEqual(togetherCard.frame.minX, 80, accuracy: 2, "Launch Together is not at the left margin")
    XCTAssertEqual(landCard.frame.minX, 680, accuracy: 2, "Land Together is not next to Launch Together")
    XCTAssertEqual(card.frame.minX, 1280, accuracy: 2, "All Videos is not next to Land Together")
    for frame in [togetherCard.frame, landCard.frame, card.frame] {
      XCTAssertEqual(frame.minY, 888, accuracy: 2, "a card does not start at 888")
      XCTAssertEqual(frame.width, 560, accuracy: 2, "a card is not 560 wide")
    }
    XCTAssertEqual(landCard.label, "Land Together, 2 to 4 launches, landing at once")
  }

  func testDownFromTheFirstStillReachesTheCardAndUpReturnsToIt() async throws {
    try await openGallery()

    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { self.togetherCard.hasFocus }, upTo: 5), "Down did not reach the card")
    XCUIRemote.shared.press(.up)

    XCTAssertTrue(wait(until: { self.app.buttons["sample-1"].hasFocus }, upTo: 5), "Up did not return to the first still")
  }

  func testDownFromTheFourthStillReachesTheCardAndUpReturnsToTheFourth() async throws {
    try await openGallery()
    goRight(3, toReach: "sample-5")

    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { self.anyCardHasFocus }, upTo: 5), "Down from the fourth still did not reach a card")
    XCUIRemote.shared.press(.up)

    XCTAssertTrue(wait(until: { self.app.buttons["sample-5"].hasFocus }, upTo: 5), "Up did not return to the fourth still")
  }

  func testTheTitleDoesNotChangeOnTheCard() async throws {
    try await openGallery()
    goRight(2, toReach: "sample-4")
    let title = hero.label
    XCTAssertFalse(title.isEmpty, "the title has no words")

    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { self.anyCardHasFocus }, upTo: 5), "Down did not reach a card")

    XCTAssertEqual(hero.label, title, "the title changed on the card")
  }

  func testBackOnTheCardLeavesTheApp() async throws {
    try await openGallery()
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { self.anyCardHasFocus }, upTo: 5), "Down did not reach a card")

    XCUIRemote.shared.press(.menu)

    XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "Back on the card did not leave the app")
  }

  func testBackFromAllVideosLandsOnTheCardAndUpReachesTheFirstStill() async throws {
    try await openGallery()
    XCTAssertTrue(app.focusAllVideosCard(), "the card did not get focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(allVideos.appears(within: 10), "All Videos did not open")

    XCUIRemote.shared.press(.menu)

    XCTAssertTrue(gallery.appears(within: 10), "Back did not return to the Gallery")
    XCTAssertTrue(wait(until: { self.card.hasFocus }, upTo: 5), "focus is not on the card")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(until: { self.app.buttons["sample-1"].hasFocus }, upTo: 5), "Up did not reach the first still")
  }

  func testWhereNoLaunchHasASignedOffTimeAllVideosHasItsCardAndLaunchTogetherHasNone() async throws {
    try await DevServer.control(["scenario": "outcomes"])
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15), "the Gallery did not appear")
    XCTAssertTrue(card.appears(within: 10), "All Videos has no card")
    XCTAssertFalse(togetherCard.exists, "Launch Together has a card")
  }
}
