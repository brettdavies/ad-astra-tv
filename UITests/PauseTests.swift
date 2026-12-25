import XCTest

@MainActor
final class PauseTests: ShortVersionCase {
  private var headsUp: XCUIElement { app.descendants(matching: .any)["headsUp"] }

  func testPlayPauseWorksOnAStreamYoungerThanAMinuteAndTheLabelFollowsTheControls() async throws {
    try await DevServer.control(["scenario": "hold"])
    try await DevServer.control(["golive": "sample-2"])
    app.launch()
    XCTAssertTrue(position.appears(within: 15), "the player did not open")
    _ = bar.appears(within: 4)
    waitForTheBarToHide()
    let pressedAt = seconds()
    XCTAssertLessThan(pressedAt, 55, "the stream was old enough for AVKit to act by itself, so this proves nothing")
    XCTAssertFalse(headsUp.exists, "the label showed with the controls hidden")

    XCUIRemote.shared.press(.playPause)
    XCTAssertTrue(bar.appears(within: 5), "the bar did not show after Play/Pause")
    XCTAssertTrue(headsUp.appears(within: 5), "the label did not show with the controls")
    XCTAssertTrue(headsUp.label.hasPrefix("Countdown on hold"), headsUp.label)
    XCTAssertTrue(isHolding(for: 0.6), "the position kept moving after Play/Pause")

    let stopped = seconds()
    XCUIRemote.shared.press(.playPause)
    XCTAssertTrue(wait(until: { seconds() > stopped + 1.5 }, upTo: 5), "the second Play/Pause did not run the video")
  }
}
