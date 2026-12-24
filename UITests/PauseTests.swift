import XCTest

@MainActor
final class PauseTests: XCTestCase {
  private let app = XCUIApplication()
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var bar: XCUIElement { app.otherElements["Media Controls"] }
  private var coverButton: XCUIElement { app.buttons["coverButton"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func seconds() -> Double {
    Double(position.value as? String ?? "") ?? 0
  }

  private func waitForTheBarToHide() {
    XCTAssertTrue(position.appears(within: 15), "the player did not open")
    _ = eventually(4) { self.bar.exists }
    XCTAssertTrue(eventually(20) { !self.bar.exists }, "the transport bar did not hide")
  }

  private func isHolding(for span: TimeInterval) -> Bool {
    var last = seconds()
    var since = Date()
    return eventually(8) {
      let now = self.seconds()
      if now != last {
        last = now
        since = Date()
      }
      return Date().timeIntervalSince(since) >= span
    }
  }

  func testPlayPauseWorksOnAStreamYoungerThanAMinute() async throws {
    try await DevServer.control(["scenario": "hold"])
    try await DevServer.control(["golive": "sample-2"])
    app.launch()
    waitForTheBarToHide()
    let pressedAt = seconds()
    XCTContext.runActivity(named: "pressed at \(pressedAt) s") { _ in }
    XCTAssertLessThan(pressedAt, 55, "the stream was old enough for AVKit to act by itself, so this proves nothing")

    XCUIRemote.shared.press(.playPause)
    XCTAssertTrue(eventually(5) { self.bar.exists }, "the bar did not show after Play/Pause")
    XCTAssertTrue(isHolding(for: 0.6), "the position kept moving after Play/Pause")

    let stopped = seconds()
    XCUIRemote.shared.press(.playPause)
    XCTAssertTrue(eventually(5) { self.seconds() > stopped + 1.5 }, "the second Play/Pause did not run the video")
  }

  func testOnALongStreamOnePressStopsItAndStaysStoppedAndTheNextRunsIt() async throws {
    try await DevServer.control(["scenario": "one-live"])
    app.launch()
    waitForTheBarToHide()

    XCUIRemote.shared.press(.playPause)
    XCTAssertTrue(isHolding(for: 0.6), "Play/Pause did not stop the video")
    let stopped = seconds()
    XCTAssertFalse(eventually(1) { self.seconds() > stopped + 0.3 }, "the app played the video again after it stopped")

    XCUIRemote.shared.press(.playPause)
    XCTAssertTrue(eventually(5) { self.seconds() > stopped + 1.5 }, "the second Play/Pause did not run the video")
  }

  func testWithACoverUpPlayPauseChangesNothing() async throws {
    try await DevServer.control(["scenario": "one-live"])
    app.launchEnvironment["COVER_AT"] = "1"
    app.launch()
    XCTAssertTrue(position.appears(within: 15), "the player did not open")
    XCTAssertTrue(coverButton.appears(within: 20), "the cover did not come up")
    XCTAssertTrue(eventually(5) { self.coverButton.hasFocus }, "the cover button has no focus")

    let before = seconds()
    XCUIRemote.shared.press(.playPause)
    XCTAssertTrue(eventually(5) { self.seconds() > before + 1.5 }, "the video stopped under the cover")
    XCTAssertTrue(coverButton.exists, "the cover went away")
    XCTAssertTrue(coverButton.hasFocus, "the cover button lost focus")
  }
}
