import XCTest

@MainActor
final class GalleryCardLayoutTests: XCTestCase, Polling {
  private static let safeTop: CGFloat = 59.5
  private static let safeBottom: CGFloat = 1020.5
  private static let focusLift: CGFloat = 14

  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var hero: XCUIElement { app.descendants(matching: .any)["galleryHero"] }
  private var card: XCUIElement { app.buttons["allVideos"] }
  private var firstCard: XCUIElement { app.buttons["launchTogether"] }
  private func part(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func openGallery(scenario: String = "nothing-live", extra: [String] = []) async throws {
    try await DevServer.control(["scenario": scenario])
    app.launchArguments += extra
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15), "the Gallery did not appear")
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 10), "the first still did not appear")
    XCTAssertTrue(wait(until: { self.app.buttons["sample-1"].hasFocus }, upTo: 5), "the first still did not get focus")
  }

  func testAThreeLineTitleIsWholeAndNothingOverlaps() async throws {
    let hero = try await assertAThreeLineTitleIsWholeAndNothingOverlaps(extra: [])
    XCTAssertEqual(hero.maxY, 532, accuracy: 2, "the title does not end at 532")
  }

  func testAThreeLineTitleIsWholeAtALargerTextSize() async throws {
    try await assertAThreeLineTitleIsWholeAndNothingOverlaps(extra: ["-AATTextSize", "larger"])
  }

  @discardableResult
  private func assertAThreeLineTitleIsWholeAndNothingOverlaps(extra: [String]) async throws -> CGRect {
    try await DevServer.control(["scenario": "long-titles"])
    app.launchArguments += extra
    app.launch()
    XCTAssertTrue(app.otherElements["playerPosition"].appears(within: 20), "the live video did not open")
    pressBackUntilTheGallery(in: app)
    XCTAssertTrue(gallery.exists, "Back did not reach the Gallery")
    XCTAssertTrue(card.appears(within: 10), "the card is missing")

    let parts = ["filterBroadcasts", "filterVideos", "galleryHero", "sample-3", "allVideos"]
    let frames = parts.map { ($0, part($0).frame) }
    for (name, frame) in frames {
      XCTAssertFalse(frame.isEmpty, "\(name) has no frame")
      XCTAssertGreaterThanOrEqual(frame.minY, Self.safeTop, "\(name) is above the safe area")
      XCTAssertLessThanOrEqual(frame.maxY, Self.safeBottom, "\(name) is below the safe area")
    }
    for (index, first) in frames.enumerated() {
      for second in frames[(index + 1)...] {
        XCTAssertFalse(first.1.intersects(second.1), "\(first.0) \(first.1) overlaps \(second.0) \(second.1)")
      }
    }
    XCTAssertGreaterThan(frames[2].1.height, 330, "the title is cut to two lines")
    return frames[2].1
  }

  func testNormalTextDoesNotScrollOnDown() async throws {
    try await openGallery()
    let (heroBefore, stillBefore) = (hero.frame, app.buttons["sample-3"].frame)

    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { self.firstCard.hasFocus }, upTo: 5), "Down did not reach the card")

    XCTAssertEqual(hero.frame, heroBefore, "the title moved")
    XCTAssertEqual(app.buttons["sample-3"].frame, stillBefore, "the stills moved")
    XCTAssertEqual(hero.frame, heroBefore, "the title moved after the stills were read")
  }

  func testTheLargestTextScrollsToTheWholeCardOnDownAndBringsTheTitleBackOnUp() async throws {
    try await assertDownShowsTheCardAndUpTheTitle(extra: ["-AATTextSize", "largest"])
  }

  func testTheLargestTextWithReduceMotionDoesTheSame() async throws {
    try await assertDownShowsTheCardAndUpTheTitle(extra: ["-AATTextSize", "largest", "-AATReduceMotion", "YES"])
  }

  private func assertDownShowsTheCardAndUpTheTitle(extra: [String]) async throws {
    try await openGallery(extra: extra)
    let heroBefore = hero.frame
    XCTAssertGreaterThanOrEqual(heroBefore.minY, Self.safeTop, "the title starts above the safe area")

    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { self.firstCard.hasFocus }, upTo: 5), "Down did not reach the card")
    XCTAssertTrue(
      wait(until: { self.firstCard.frame.maxY <= Self.safeBottom + Self.focusLift }, upTo: 5),
      "the card is not inside the safe area: \(firstCard.frame)"
    )
    XCTAssertGreaterThanOrEqual(firstCard.frame.minY, Self.safeTop - Self.focusLift, "the card starts above the safe area")
    XCTAssertGreaterThan(firstCard.frame.height, 400, "the card did not grow: \(firstCard.frame)")
    XCTAssertGreaterThanOrEqual(firstCard.frame.minX, 80 - Self.focusLift, "the card is left of the margin")
    XCTAssertLessThanOrEqual(firstCard.frame.maxX, 1840 + Self.focusLift, "the card is right of the margin")

    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(until: { self.app.buttons["sample-1"].hasFocus }, upTo: 5), "Up did not reach the first still")
    XCTAssertTrue(
      wait(until: { abs(self.hero.frame.minY - heroBefore.minY) < 2 && abs(self.hero.frame.height - heroBefore.height) < 2 }, upTo: 5),
      "the title did not come back: \(hero.frame) against \(heroBefore)"
    )
  }
}
