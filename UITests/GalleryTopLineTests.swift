import XCTest

@MainActor
final class GalleryTopLineTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var nextLaunch: XCUIElement { app.buttons["nextLaunchButton"] }
  private var watchLive: XCUIElement { app.buttons["watchLive"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func line() -> [CGRect] {
    [nextLaunch, app.buttons["galleryMultiview"], app.buttons["settingsButton"]].map(\.frame)
  }

  private func assertSame(_ now: [CGRect], as before: [CGRect], _ message: String) {
    XCTAssertEqual(now.count, before.count, message)
    for (a, b) in zip(now, before) {
      XCTAssertEqual(a.minX, b.minX, accuracy: 1, message)
      XCTAssertEqual(a.minY, b.minY, accuracy: 1, message)
      XCTAssertEqual(a.width, b.width, accuracy: 1, message)
      XCTAssertEqual(a.height, b.height, accuracy: 1, message)
    }
  }

  func testABroadcastThatGoesLiveWhileNextLaunchHasFocusLeavesTheLineAndTheRowAloneUntilFocusLeaves() async throws {
    try await openTheGallery(app, scenario: "nothing-live")
    let first = app.buttons["sample-1"]
    XCTAssertFalse(app.buttons["sample-6"].exists, "a posted video is in a new install's row")
    XCTAssertTrue(app.buttons["sample-7"].exists, "the broadcast after the posted video is missing")
    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(until: { self.nextLaunch.hasFocus }, upTo: 5), "Up did not reach the nearest button")
    let (lineBefore, firstBefore, label) = (line(), first.frame, nextLaunch.label)

    try await DevServer.control(["golive": "sample-2"])
    let live = app.buttons["sample-2"]
    XCTAssertTrue(wait(until: { live.exists && live.label.contains("live broadcast") }, upTo: 30), "the live still was not added")

    XCTAssertTrue(nextLaunch.hasFocus, "focus moved when something went live")
    XCTAssertEqual(nextLaunch.label, label, "the countdown text changed under focus")
    XCTAssertFalse(watchLive.exists, "Watch Live took the place under focus")
    assertSame(line(), as: lineBefore, "the line moved")
    XCTAssertEqual(first.frame.minX, firstBefore.minX, accuracy: 1, "the row jumped")

    XCUIRemote.shared.press(.down)
    XCTAssertTrue(watchLive.appears(within: 5), "the first button did not change once focus left")
    XCTAssertEqual(watchLive.label, "Watch Live, Sample Flight 2")
    XCTAssertFalse(nextLaunch.exists, "Next Launch stayed")
    XCTAssertTrue(wait(until: { first.hasFocus }, upTo: 5), "Down did not return to the first still")
  }
}
