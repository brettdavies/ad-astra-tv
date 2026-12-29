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
    app.launchArguments = ["-AATReset", "YES"]
    try await DevServer.control(["scenario": "years"])
  }

  func testAVideoFarDownTheListTakesFocusAndBackReturnsToItsStill() {
    app.launch()
    XCTAssertTrue(still("sample-1").appears(within: 20), "no list")
    XCTAssertTrue(app.focusAllVideosCard(), "the Browse Videos card did not get focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(allVideos.appears(within: 15), "Browse Videos did not open")
    XCTAssertTrue(eventually(10) { self.still("sample-1").hasFocus }, "the first still has no focus")
    for _ in 0 ..< 9 { XCUIRemote.shared.press(.down) }
    XCTAssertTrue(eventually(10) { !self.still("sample-1").exists }, "the grid is at the top")
    let deep = focusedButtonID(in: app)
    XCTAssertTrue(deep.hasPrefix("sample-"), "no still has focus: \(deep)")
    XCUIRemote.shared.press(.playPause)
    XCTAssertTrue(position.appears(within: 20), "the video did not play")
    pressBackUntil(allVideos, in: app)

    XCTAssertTrue(allVideos.exists, "Back did not return to Browse Videos")
    XCTAssertTrue(eventually(10) { self.still(deep).hasFocus }, "focus is not on \(deep)")
    XCTAssertFalse(still("sample-1").exists, "the grid is at the top, not at the still that was left")
  }
}
