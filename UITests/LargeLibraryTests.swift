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

  func testTheStillInFocusIsNeverUnderWatchLive() async throws {
    app.launchArguments += ["-AATTextSize", "largest"]
    app.launch()
    XCTAssertTrue(still("sample-1").appears(within: 20), "no list")
    XCTAssertTrue(app.focusAllVideosCard(), "the Browse Videos card did not get focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually(10) { self.still("sample-1").hasFocus }, "the first still has no focus")
    for _ in 0 ..< 3 { XCUIRemote.shared.press(.down) }
    for _ in 0 ..< 2 { XCUIRemote.shared.press(.right) }
    try await DevServer.control(["golive": "sample-2"])
    let notice = app.descendants(matching: .any)["liveNotice"]
    XCTAssertTrue(notice.appears(within: 30), "the notice did not come")
    let below = focusedButtonID(in: app)
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(
      eventually(5) {
        let id = self.focusedButtonID(in: self.app)
        return id.hasPrefix("sample-") && id != below && !self.still(id).frame.intersects(notice.frame)
      },
      "the still in focus is under the notice: \(still(focusedButtonID(in: app)).frame) and \(notice.frame)"
    )
  }

  func testATallFirstStillLeavesThePageAtItsTop() async throws {
    try await DevServer.control(["scenario": "long-titles"])
    app.launchArguments += ["-AATTextSize", "largest"]
    app.launch()
    XCTAssertTrue(position.appears(within: 20), "the livestream did not open")
    pressBackUntilTheGallery(in: app)
    XCTAssertTrue(app.focusAllVideosCard(), "the Browse Videos card did not get focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(eventually(10) { self.still("sample-1").hasFocus }, "the first still has no focus")
    let title = app.descendants(matching: .any)["allVideosTitle"]
    _ = eventually(2) { false }
    XCTAssertEqual(title.frame.minY, 24, accuracy: 2, "the page scrolled its title up")
  }
}
