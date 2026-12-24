import XCTest

@MainActor
final class SplitLibraryTests: XCTestCase {
  private static let allTheVideos = 600

  private let app = XCUIApplication()
  private var allVideosTile: XCUIElement { app.buttons["allVideos"] }

  override func setUp() async throws {
    continueAfterFailure = false
    executionTimeAllowance = 170
    app.launchArguments = ["-AATReset", "YES"]
  }

  override func tearDown() async throws {
    try? await DevServer.control(["down": "off"])
  }

  private var videoCount: Int? {
    let words = NSPredicate(format: "label CONTAINS 'newest first'")
    let fact = app.descendants(matching: .any).matching(words).firstMatch
    guard fact.exists, let match = fact.label.firstMatch(of: /([0-9]+) videos?, newest first/) else { return nil }
    return Int(match.1)
  }

  private func launchAndFocusTheAllVideosTile(_ arguments: [String]) -> Bool {
    app.launchArguments = arguments
    app.launch()
    guard app.buttons["sample-1"].appears(within: 20) else { return false }
    for _ in 0 ..< 25 where !allVideosTile.hasFocus { XCUIRemote.shared.press(.right) }
    return allVideosTile.hasFocus
  }

  private func countOnTheAllVideosTile(_ scenario: String) async throws -> Int {
    try await DevServer.control(["scenario": scenario])
    XCTAssertTrue(launchAndFocusTheAllVideosTile(["-AATReset", "YES"]), "the All Videos still did not get focus")
    XCTAssertTrue(eventually(30) { self.videoCount == Self.allTheVideos }, "\(scenario): \(String(describing: videoCount))")
    return try XCTUnwrap(videoCount)
  }

  func testTheAllVideosStillReachesTheSameNumberWhenTheOlderOnesAreInASecondFile() async throws {
    let years = try await countOnTheAllVideosTile("years")
    app.terminate()
    let split = try await countOnTheAllVideosTile("two-lists")
    XCTAssertEqual(split, years)
  }

  func testAfterOneOpenAnOfflineRelaunchShowsTheNoConnectionNoticeOverTheSavedStills() async throws {
    _ = try await countOnTheAllVideosTile("two-lists")
    app.terminate()
    app.launchArguments = ["-AATOffline", "YES"]
    app.launch()

    XCTAssertTrue(app.staticTexts["No Connection"].appears(within: 15), "no message")
    XCTAssertTrue(
      app.staticTexts["Videos will be ready to play when this Apple TV is back online."].exists, "no saved copy"
    )
    XCTAssertFalse(allVideosTile.exists, "a saved copy is reachable while offline")
  }

  func testAfterOneOpenARelaunchWithTheServerDownShowsTheSameNumberFromTheSavedFiles() async throws {
    _ = try await countOnTheAllVideosTile("two-lists")
    app.terminate()
    try await DevServer.control(["down": "on"])

    XCTAssertTrue(launchAndFocusTheAllVideosTile([]), "the saved stills did not show with the server down")
    XCTAssertTrue(
      eventually(30) { self.videoCount == Self.allTheVideos }, "saved files: \(String(describing: videoCount))"
    )
  }
}
