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
}
