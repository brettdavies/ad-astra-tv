import XCTest

@MainActor
final class LargeLibraryTests: XCTestCase {
  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var allVideos: XCUIElement { app.descendants(matching: .any)["allVideosScreen"] }
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var tryAgain: XCUIElement { app.buttons["tryAgain"] }
  private func still(_ id: String) -> XCUIElement { app.buttons[id] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES", "-AATShowsVideos", "YES"]
    try await DevServer.control(["scenario": "years"])
  }

  private func openAllVideosFromTheRow() {
    app.launch()
    XCTAssertTrue(still("sample-1").appears(within: 20), "the first still did not appear")
    XCTAssertTrue(app.focusAllVideosCard(), "the All Videos card did not get focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(allVideos.appears(within: 10), "All Videos did not open")
    XCTAssertTrue(eventually(5) { self.still("sample-1").hasFocus }, "the first still has no focus")
  }

  func testAVideoFarDownTheListTakesFocusAndBackReturnsToItsStill() throws {
    app.launch()
    XCTAssertTrue(gallery.appears(within: 20), "no list")
    try app.open(XCTUnwrap(URL(string: "adastratv://video/sample-601")))

    XCTAssertTrue(allVideos.appears(within: 15), "All Videos did not open")
    XCTAssertTrue(eventually(10) { self.still("sample-601").hasFocus }, "sample-601 has no focus")
    XCTAssertFalse(still("sample-1").exists, "the grid is at the top")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(position.appears(within: 20), "the video did not play")
    XCTAssertTrue(app.otherElements["Media Controls"].vanishes(within: 20), "the transport bar stayed up")
    XCUIRemote.shared.press(.menu)

    XCTAssertTrue(allVideos.appears(within: 10), "Back did not return to All Videos")
    XCTAssertTrue(eventually(10) { self.still("sample-601").hasFocus }, "focus is not on sample-601")
    XCTAssertFalse(still("sample-1").exists, "the grid is at the top, not at the still that was left")
  }

  func testOfflineAfterAFullLoadShowsTheMessageOverTheSavedStillsWithTryAgainFocused() {
    app.launch()
    XCTAssertTrue(still("sample-1").appears(within: 20), "the first still did not appear")
    app.terminate()
    app.launchArguments = ["-AATOffline", "YES"]
    app.launch()

    XCTAssertTrue(app.staticTexts["No Connection"].appears(within: 15), "no message")
    XCTAssertTrue(
      app.staticTexts["Videos will be ready to play when this Apple TV is back online."].exists, "no saved stills"
    )
    XCTAssertTrue(eventually(5) { self.tryAgain.hasFocus }, "Try Again has no focus")
    XCTAssertFalse(still("sample-1").exists, "a dimmed still is reachable")
  }
}
