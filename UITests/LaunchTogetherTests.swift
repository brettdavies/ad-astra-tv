import XCTest

@MainActor
final class LaunchTogetherTests: LaunchTogetherUITestCase {
  func testTwoPastLaunchesStartTogetherAndKeepTheSameClockAfterThirtySeconds() async throws {
    try await openTwoPastLaunches()
    press("control-launchTogether")
    XCTAssertTrue(wait { !controlsAreOpen }, "Select left the controls open")
    XCTAssertTrue(wait(upTo: 30) { clocks.count == 2 }, "the clocks did not appear: \(clocks)")
    XCTAssertTrue(sharedClock.waitForExistence(timeout: 10), "the shared clock did not show")
    var largest = 0.0
    let reached = wait(upTo: 90) {
      let seconds = Array(clocks.values)
      guard seconds.count == 2, let low = seconds.min(), let high = seconds.max() else { return false }
      if low >= 3 { largest = max(largest, high - low) }
      return low >= 8
    }
    XCTAssertTrue(reached, "the pictures did not get thirty seconds past the start: \(clocks)")
    XCTAssertLessThan(largest, 0.5, "the two clocks drifted apart")
    keep("largest difference \(largest) s")
  }

  func testTheRemoteDrivesTheTogetherControls() async throws {
    try await openTwoPastLaunches()
    XCTAssertTrue(controlsAreOpen)
    XCTAssertTrue(element("control-two").exists, "Two is missing before it is on")
    XCTAssertTrue(element("control-upToFour").exists, "Up to Four is missing before it is on")

    press("control-launchTogether")
    XCTAssertTrue(wait { !controlsAreOpen }, "Select left the controls open")
    XCTAssertTrue(wait(upTo: 30) { clocks.count == 2 && sharedClock.exists }, "it did not turn on: \(clocks)")

    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { controlsAreOpen }, "Down did not open the controls")
    XCTAssertTrue(wait { element("control-liftoff").exists }, "the buttons did not change")
    XCTAssertFalse(element("control-two").exists, "Two stayed while it is on")
    XCTAssertFalse(element("control-upToFour").exists, "Up to Four stayed while it is on")
    for id in ["control-launchTogether", "control-liftoff", "control-nextMoment", "control-remove"] {
      XCTAssertTrue(element(id).exists, "\(id) is missing while it is on")
    }
    XCTAssertFalse(sharedClock.exists, "the clock stayed over the open controls")

    focus("control-nextMoment")
    let before = try XCTUnwrap(clocks.values.min())
    let target = nextMomentTarget(after: before)
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(wait { !controlsAreOpen }, "Next Moment left the controls open")
    XCTAssertTrue(
      wait(upTo: 30) { clocks.count == 2 && clocks.values.allSatisfy { abs($0 - target) < 4 } },
      "Next Moment did not go to \(target): \(clocks)"
    )

    press("control-liftoff")
    XCTAssertTrue(wait { !controlsAreOpen }, "Liftoff left the controls open")
    XCTAssertTrue(
      wait(upTo: 30) { clocks.count == 2 && clocks.values.allSatisfy { $0 < -20 && $0 > -31 } },
      "Liftoff did not go back to thirty seconds before: \(clocks)"
    )
    let after = largestGap(over: 8)
    XCTAssertGreaterThan(after.reads, 3, "the clocks were not read after Liftoff")
    XCTAssertLessThan(after.gap, 0.5, "the two clocks drifted apart after Liftoff")
    keep("largest difference after a restart \(after.gap) s over \(after.reads) reads")

    press("control-launchTogether")
    XCTAssertTrue(wait { !controlsAreOpen }, "Select left the controls open")
    XCTAssertTrue(wait { !sharedClock.exists && clocks.isEmpty }, "it did not turn off: \(clocks)")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { controlsAreOpen }, "Down did not open the controls")
    XCTAssertTrue(wait { element("control-two").exists }, "Two did not come back when it turned off")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(wait { !controlsAreOpen }, "Back did not close the controls")
    XCTAssertTrue(readout.exists, "Back left the split")
  }

  /// Liftoff and the two listed moments of the development scenario, ten seconds before the next one that is far enough ahead.
  private func nextMomentTarget(after clock: Double) -> Double {
    let moments: [Double] = [0, 58, 389]
    return moments.first { $0 - clock > 11 }.map { $0 - 10 } ?? clock
  }
}
