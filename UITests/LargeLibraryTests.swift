import XCTest

@MainActor
final class LargeLibraryTests: XCTestCase {
  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var allVideos: XCUIElement { app.descendants(matching: .any)["allVideosScreen"] }
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private func still(_ id: String) -> XCUIElement { app.buttons[id] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES", "-AATShowsVideos", "YES"]
    try await DevServer.control(["scenario": "years"])
  }

  func testAVideoFarDownTheListTakesFocusAndBackReturnsToItsStill() throws {
    app.launch()
    XCTAssertTrue(gallery.appears(within: 20), "no list")
    try app.open(XCTUnwrap(URL(string: "adastratv://video/sample-601")))

    XCTAssertTrue(allVideos.appears(within: 15), "Browse Videos did not open")
    XCTAssertTrue(eventually(10) { self.still("sample-601").hasFocus }, "sample-601 has no focus")
    XCTAssertFalse(still("sample-1").exists, "the grid is at the top")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(position.appears(within: 20), "the video did not play")
    pressBackUntil(allVideos, in: app)

    XCTAssertTrue(allVideos.exists, "Back did not return to Browse Videos")
    XCTAssertTrue(eventually(10) { self.still("sample-601").hasFocus }, "focus is not on sample-601")
    XCTAssertFalse(still("sample-1").exists, "the grid is at the top, not at the still that was left")
  }
}
