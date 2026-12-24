import XCTest

@MainActor
final class SplitLibraryTests: XCTestCase {
  private static let allTheVideos = 600

  private let app = XCUIApplication()
  private var allVideosCard: XCUIElement { app.buttons["allVideos"] }

  override func setUp() async throws {
    continueAfterFailure = false
    executionTimeAllowance = 170
    app.launchArguments = ["-AATReset", "YES"]
  }

  override func tearDown() async throws {
    try? await DevServer.control(["down": "off"])
  }

  private var videoCount: Int? {
    let count = app.descendants(matching: .any)["launchCount"]
    guard count.exists, let match = count.label.firstMatch(of: /([0-9]+) videos?/) else { return nil }
    return Int(match.1)
  }

  private func launchAndOpenAllVideos(_ arguments: [String]) -> Bool {
    app.launchArguments = arguments
    app.launch()
    guard app.buttons["sample-1"].appears(within: 20), app.focusAllVideosCard() else { return false }
    XCUIRemote.shared.press(.select)
    guard app.descendants(matching: .any)["allVideosScreen"].appears(within: 10) else { return false }
    return eventually(5) { self.app.buttons["sample-1"].hasFocus } && app.chooseAllYears()
  }

  private func countOnTheAllVideosPage(_ scenario: String) async throws -> Int {
    try await DevServer.control(["scenario": scenario])
    XCTAssertTrue(launchAndOpenAllVideos(["-AATReset", "YES", "-AATShowsVideos", "YES"]), "All Videos did not open with All Years chosen")
    XCTAssertTrue(eventually(30) { self.videoCount == Self.allTheVideos }, "\(scenario): \(String(describing: videoCount))")
    return try XCTUnwrap(videoCount)
  }

  func testAllVideosReachesTheSameNumberWhenTheOlderOnesAreInASecondFile() async throws {
    let years = try await countOnTheAllVideosPage("years")
    app.terminate()
    let split = try await countOnTheAllVideosPage("two-lists")
    XCTAssertEqual(split, years)
  }

  func testAfterOneOpenAnOfflineRelaunchShowsTheNoConnectionNoticeOverTheSavedStills() async throws {
    _ = try await countOnTheAllVideosPage("two-lists")
    app.terminate()
    app.launchArguments = ["-AATOffline", "YES"]
    app.launch()

    XCTAssertTrue(app.staticTexts["No Connection"].appears(within: 15), "no message")
    XCTAssertTrue(
      app.staticTexts["Videos will be ready to play when this Apple TV is back online."].exists, "no saved copy"
    )
    XCTAssertFalse(allVideosCard.exists, "a saved copy is reachable while offline")
  }

  func testAfterOneOpenARelaunchWithTheServerDownShowsTheSameNumberFromTheSavedFiles() async throws {
    _ = try await countOnTheAllVideosPage("two-lists")
    app.terminate()
    try await DevServer.control(["down": "on"])

    XCTAssertTrue(launchAndOpenAllVideos([]), "the saved stills did not open with the server down")
    XCTAssertTrue(
      eventually(30) { self.videoCount == Self.allTheVideos }, "saved files: \(String(describing: videoCount))"
    )
  }
}
