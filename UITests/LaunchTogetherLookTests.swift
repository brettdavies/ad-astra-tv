import XCTest

@MainActor
final class LaunchTogetherLookTests: LaunchTogetherUITestCase {
  func testTheMainPathWithTheUsualSettings() async throws {
    try await look("usual", arguments: [])
  }

  func testTheMainPathWithTheLargestText() async throws {
    try await look("largest text", arguments: ["-AATTextSize", "largest"])
  }

  func testTheMainPathWithIncreaseContrast() async throws {
    try await look("increase contrast", arguments: ["-AATContrast", "YES"])
  }

  func testTheMainPathWithReduceTransparency() async throws {
    try await look("reduce transparency", arguments: ["-AATSolid", "YES"])
  }

  func testTheMainPathWithReduceMotion() async throws {
    try await look("reduce motion", arguments: ["-AATReduceMotion", "YES"])
  }

  func testTheClockAndTheControlsAreAnnouncedInOrder() async throws {
    app.launchArguments += ["-AATVoiceOver", "YES"]
    try await turnOn()
    XCTAssertEqual(sharedClock.label, "Launch clock")
    XCTAssertFalse((sharedClock.value as? String ?? "").isEmpty, "the clock has nothing to say")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { controlsAreOpen }, "Down did not open the controls")
    let labels = [
      "control-launchTogether": "Launch Together", "control-liftoff": "Liftoff", "control-nextMoment": "Next Moment",
      "control-remove": "Remove",
    ]
    for (id, label) in labels {
      XCTAssertTrue(wait { element(id).exists }, "\(id) is missing")
      XCTAssertEqual(element(id).label, label)
    }
    XCTAssertTrue(element("control-launchTogether").isSelected, "the button does not read as selected while it is on")
    XCTAssertFalse(element("control-liftoff").isSelected)
    let order = ["control-launchTogether", "control-liftoff", "control-nextMoment", "control-remove"]
    let positions = order.map { element($0).frame.minX }
    XCTAssertEqual(positions, positions.sorted(), "the buttons are not in order from the left: \(positions)")
  }

  private func turnOn() async throws {
    try await openTwoPastLaunches()
    press("control-launchTogether")
    XCTAssertTrue(wait { !controlsAreOpen }, "Select left the controls open")
    XCTAssertTrue(wait(upTo: 30) { clocks.count == 2 && sharedClock.exists }, "it did not turn on: \(clocks)")
  }

  private func look(_ name: String, arguments: [String]) async throws {
    app.launchArguments += arguments
    try await turnOn()
    keepScreen("\(name), on, with the clock over the pictures")
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait { controlsAreOpen }, "Down did not open the controls")
    XCTAssertTrue(wait { element("control-liftoff").exists }, "the buttons did not change")
    keepScreen("\(name), on, with the controls open")
  }
}
