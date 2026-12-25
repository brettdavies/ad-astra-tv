import XCTest

@MainActor
final class SplitReturnTests: LaunchTogetherUITestCase {
  private var playersOpen: Int? { field("players=").flatMap(Int.init) }
  private var allPlaying: Bool { tiles.count == 2 && tiles.allSatisfy { $0.state == "playing" } }

  private var clocksAgree: Bool {
    let seconds = Array(clocks.values)
    guard seconds.count == 2, let low = seconds.min(), let high = seconds.max() else { return false }
    return high - low < 0.5
  }

  func testTwoPicturesInLaunchTogetherAreStillLinedUpAfterHomeAndBack() async throws {
    try await openTwoPastLaunches()
    press("control-launchTogether")
    XCTAssertTrue(wait { !controlsAreOpen }, "Select left the controls open")
    XCTAssertTrue(wait(upTo: 30) { clocks.count == 2 }, "the clocks did not appear: \(clocks)")
    XCTAssertTrue(sharedClock.waitForExistence(timeout: 10), "the shared clock did not show")
    XCTAssertTrue(wait(upTo: 40) { clocks.values.allSatisfy { $0 >= 3 } }, "the pictures did not start: \(clocks)")
    let pictures = Set(tiles.map(\.id))
    let soundBefore = sound
    keepScreen("before Home")

    XCUIDevice.shared.press(.home)
    XCTAssertTrue(app.wait(for: .runningBackground, timeout: 20), "the app stayed in front")
    app.activate()

    XCTAssertTrue(wait(upTo: 30) { readout.exists && allPlaying }, "the pictures did not play again")
    XCTAssertEqual(Set(tiles.map(\.id)), pictures, "the pictures changed")
    XCTAssertEqual(sound, soundBefore, "the sound moved")
    XCTAssertTrue(sharedClock.waitForExistence(timeout: 10), "Launch Together went off")
    XCTAssertEqual(playersOpen, 2, "another player was opened")
    XCTAssertTrue(wait(upTo: 10) { clocksAgree }, "the two clocks are apart: \(clocks)")
    keepScreen("after Home")
  }
}
