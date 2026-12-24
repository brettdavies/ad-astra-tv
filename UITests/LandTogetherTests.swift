import XCTest

@MainActor
final class LandTogetherTests: LaunchTogetherUITestCase {
  func testTwoLandingsStartAMinuteBeforeAndKeepTheSameClock() async throws {
    app.launchArguments += ["-AATVoiceOver", "YES"]
    try await openTwoLandingLaunches()
    XCTAssertTrue(wait { element("control-landTogether").exists }, "Land Together is missing")
    XCTAssertTrue(element("control-launchTogether").exists, "Launch Together is missing")
    turnOnOrSwitch("control-landTogether")
    XCTAssertTrue(wait { everyClock(isBetween: -61, and: -45) }, "they did not start a minute before: \(clocks)")
    XCTAssertEqual(sharedClock.label, "Landing clock")
    XCTAssertTrue(sharedClockSays.hasPrefix("Landing in"), "the clock says \(sharedClockSays)")
    let spread = largestSpread(over: 8, pictures: 2)
    XCTAssertGreaterThan(spread.reads, 3, "the clocks were not read")
    XCTAssertLessThan(spread.gap, 0.5, "the two clocks drifted apart")
    keep("largest difference \(spread.gap) s over \(spread.reads) reads")
  }

  func testNextMomentReachesTheLandingAndTheClockSaysLanding() async throws {
    try await openTwoLandingLaunches()
    turnOnOrSwitch("control-landTogether")
    nextMoment(reaching: -10)
    XCTAssertTrue(wait(upTo: 30) { sharedClockSays == "Landing" }, "the clock never said Landing: \(sharedClockSays)")
    XCTAssertTrue(wait(upTo: 30) { sharedClockSays.hasSuffix("after landing") }, "the clock says \(sharedClockSays)")
  }

  func testTheTwoModesSwitchAndTurnOff() async throws {
    try await openTwoLandingLaunches()
    turnOnOrSwitch("control-landTogether")
    XCTAssertTrue(wait { everyClock(isBetween: -61, and: -45) }, "it did not start in landing: \(clocks)")

    turnOnOrSwitch("control-launchTogether")
    XCTAssertTrue(wait { everyClock(isBetween: -31, and: -20) }, "Launch Together did not start thirty seconds before: \(clocks)")
    XCTAssertTrue(sharedClockSays.hasSuffix("before liftoff"), "the clock says \(sharedClockSays)")

    turnOnOrSwitch("control-landTogether")
    XCTAssertTrue(wait { everyClock(isBetween: -61, and: -45) }, "it did not go back to landing: \(clocks)")

    press("control-landTogether")
    XCTAssertTrue(wait { !controlsAreOpen }, "Select left the controls open")
    XCTAssertTrue(wait { !sharedClock.exists && clocks.isEmpty }, "it did not turn off: \(clocks)")
  }

  func testTheRowOffersOnlyLaunchesWithABoosterLanding() async throws {
    try await openTwoLandingLaunches()
    XCTAssertTrue(wait { element("add-sample-4").exists }, "the row lacks the launch without a landing before it is on")
    turnOnOrSwitch("control-landTogether")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { controlsAreOpen }, "Down did not open the controls")
    XCTAssertTrue(wait { element("add-sample-5").exists && element("add-sample-6").exists }, "the row lacks the landings")
    XCTAssertFalse(element("add-sample-4").exists, "the row offers a launch with no booster landing")
    closeTheControls()

    add("sample-5", making: 3)
    add("sample-6", making: 4)
    let spread = largestSpread(over: 8, pictures: 4)
    XCTAssertGreaterThan(spread.reads, 3, "the clocks were not read")
    XCTAssertLessThan(spread.gap, 0.5, "the four clocks drifted apart")
    keep("largest difference \(spread.gap) s over \(spread.reads) reads")
  }

  func testTheControlsReadInOrderWithBothModes() async throws {
    app.launchArguments += ["-AATVoiceOver", "YES"]
    try await openTwoLandingLaunches()
    turnOnOrSwitch("control-landTogether")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { controlsAreOpen }, "Down did not open the controls")
    let labels = [
      "control-launchTogether": "Launch Together", "control-landTogether": "Land Together", "control-landing": "Landing",
      "control-nextMoment": "Next Moment", "control-remove": "Remove",
    ]
    for (id, label) in labels {
      XCTAssertTrue(wait { element(id).exists }, "\(id) is missing")
      XCTAssertEqual(element(id).label, label)
    }
    XCTAssertFalse(element("control-liftoff").exists, "Liftoff stayed while landing is on")
    XCTAssertTrue(element("control-landTogether").isSelected, "Land Together does not read as selected while it is on")
    XCTAssertFalse(element("control-launchTogether").isSelected)
    let order = ["control-launchTogether", "control-landTogether", "control-landing", "control-nextMoment", "control-remove"]
    let positions = order.map { element($0).frame.minX }
    XCTAssertEqual(positions, positions.sorted(), "the buttons are not in order from the left: \(positions)")
  }
}
