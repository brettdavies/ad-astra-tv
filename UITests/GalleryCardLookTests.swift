import XCTest

@MainActor
final class GalleryCardLookTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func keepScreen(_ name: String) {
    let screen = XCTAttachment(screenshot: app.screenshot())
    screen.name = name
    screen.lifetime = .keepAlways
    add(screen)
  }

  private func openGallery(scenario: String, extra: [String] = []) async throws {
    try await DevServer.control(["scenario": scenario])
    app.launchArguments += extra
    app.launch()
    XCTAssertTrue(gallery.appears(within: 15), "the Gallery did not appear")
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 10), "the first still did not appear")
    XCTAssertTrue(wait(until: { self.app.buttons["sample-1"].hasFocus }, upTo: 5), "the first still did not get focus")
  }

  private func openGalleryFromTheLiveVideo(scenario: String) async throws {
    try await DevServer.control(["scenario": scenario])
    app.launch()
    XCTAssertTrue(app.otherElements["playerPosition"].appears(within: 20), "the live video did not open")
    pressBackUntilTheGallery(in: app)
    XCTAssertTrue(gallery.exists, "Back did not reach the Gallery")
    XCTAssertTrue(app.buttons["allVideos"].appears(within: 10), "the card is missing")
    app.waitForFocus()
  }

  func testAtRest() async throws {
    try await openGallery(scenario: "nothing-live")
    keepScreen("U34a-1-at-rest")
  }

  func testTheCardFocused() async throws {
    try await openGallery(scenario: "nothing-live")
    XCTAssertTrue(app.focusAllVideosCard(), "the card did not get focus")
    keepScreen("U34a-2-card-focused")
  }

  func testOneLive() async throws {
    try await openGalleryFromTheLiveVideo(scenario: "one-live")
    keepScreen("U34a-3-one-live")
  }

  func testLongTitles() async throws {
    try await openGalleryFromTheLiveVideo(scenario: "long-titles")
    keepScreen("U34a-4-long-titles")
  }

  func testTheLargestTextAfterDown() async throws {
    try await openGallery(scenario: "nothing-live", extra: ["-AATTextSize", "largest"])
    XCTAssertTrue(app.focusAllVideosCard(), "the card did not get focus")
    XCTAssertTrue(wait(until: { self.app.buttons["allVideos"].frame.maxY <= 1035 }, upTo: 5), "the page did not scroll")
    keepScreen("U34a-5-largest-text-after-down")
  }

  func testIncreaseContrast() async throws {
    try await openGallery(scenario: "nothing-live", extra: ["-AATContrast", "YES"])
    keepScreen("U34a-6-increase-contrast")
  }
}
