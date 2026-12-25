import XCTest

@MainActor
final class LibraryTests: XCTestCase {
  private let app = XCUIApplication()
  private var screen: XCUIElement { app.descendants(matching: .any)["allVideosScreen"] }
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var position: XCUIElement { app.otherElements["playerPosition"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES", "-AATShowsVideos", "YES"]
  }

  private func openAllVideos(extra: [String] = []) async throws {
    try await DevServer.control(["scenario": "large"])
    app.launchArguments += extra
    app.launch()
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 20), "the first still did not appear")
    XCTAssertTrue(app.focusAllVideosCard(), "the All Videos card did not get focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(screen.appears(within: 10), "All Videos did not open")
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 10), "the grid shows no still")
  }

  func testTheGridShowsFourAcrossAtFourTenWithTheNewestFirstUnderAMonth() async throws {
    try await openAllVideos()

    XCTAssertTrue(app.staticTexts["All Videos"].exists, "the title is missing")
    XCTAssertTrue(
      app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH 'month-'")).firstMatch.exists,
      "no month heading shows"
    )
    let (second, fourth, fifth) = (
      app.buttons["sample-3"].frame, app.buttons["sample-5"].frame, app.buttons["sample-6"].frame
    )
    XCTAssertEqual(second.width, 410, accuracy: 2, "the still is not 410 wide")
    XCTAssertEqual(second.minX, 530, accuracy: 2, "the second still is not one slot from the first")
    XCTAssertEqual(fourth.minX, 1430, accuracy: 2, "the fourth still is not in the fourth column")
    XCTAssertGreaterThan(fifth.minY, second.maxY, "the fifth still is not on the next row")
    XCTAssertTrue(app.buttons["sample-1"].hasFocus, "the first still does not have focus")
    let (broadcast, posted) = (app.buttons["sample-1"].label, app.buttons["sample-6"].label)
    XCTAssertTrue(broadcast.hasPrefix("Sample Flight 1, "), broadcast)
    XCTAssertFalse(broadcast.contains("Broadcast") || broadcast.contains("posted video"), broadcast)
    XCTAssertTrue(posted.hasPrefix("Sample Film 6, posted video, "), posted)
  }

  func testTheLargestTextDropsTheGridToThreeAcross() async throws {
    try await openAllVideos(extra: ["-AATTextSize", "largest"])

    XCTAssertEqual(app.buttons["sample-4"].frame.minX, 980, accuracy: 2, "the third column is missing")
    XCTAssertGreaterThan(app.buttons["sample-5"].frame.minY, app.buttons["sample-1"].frame.maxY, "a fourth column shows")
    XCTAssertLessThanOrEqual(app.buttons["sample-4"].frame.maxX, 1840.5)
  }

  func testScrollingToTheEndOpeningAVideoAndBackReturnsToItsStill() async throws {
    executionTimeAllowance = 170
    try await openAllVideos()
    var last = ""
    for _ in 0 ..< 100 {
      XCUIRemote.shared.press(.down)
      let now = focusedButtonID(in: app)
      if now == last { break }
      last = now
    }
    XCTAssertFalse(last.isEmpty, "no still has focus")
    XCTAssertNotEqual(last, "sample-1", "the grid did not scroll")
    XCTAssertTrue(eventually(3) { self.focusedButtonID(in: self.app) == last }, "focus moved off \(last)")

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(position.appears(within: 20), "the video did not play")
    XCTAssertTrue(app.otherElements["Media Controls"].vanishes(within: 20), "the transport bar stayed up")
    app.waitForFocus()
    XCUIRemote.shared.press(.menu)

    XCTAssertTrue(screen.appears(within: 10), "Back did not return to All Videos")
    XCTAssertTrue(eventually(10) { self.app.buttons[last].exists && self.app.buttons[last].hasFocus }, "focus is not on \(last)")
    XCTAssertFalse(app.buttons["sample-1"].exists, "the grid is at the top, not at the still that was left")
  }

  func testBackFromTheGridReturnsToTheAllVideosCard() async throws {
    try await openAllVideos()

    XCUIRemote.shared.press(.menu)

    XCTAssertTrue(gallery.appears(within: 10), "Back did not return to the Gallery")
    XCTAssertTrue(eventually(5) { self.app.buttons["allVideos"].hasFocus }, "focus is not on the All Videos card")
    XCTAssertTrue(
      app.descendants(matching: .any)["galleryHero"].label.hasPrefix("Sample Flight 1"), "the title is not the first video's"
    )
  }
}
