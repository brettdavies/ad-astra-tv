import XCTest

@MainActor
final class LandTogetherLookTests: LaunchTogetherUITestCase {
  func testTheClockAroundTheLandingWithTwoAndWithFourPictures() async throws {
    try await openTwoLandingLaunches()
    turnOnOrSwitch("control-landTogether")
    try await aroundTheLanding("two pictures")

    openTheControls()
    XCTAssertTrue(wait { element("control-landing").exists }, "the buttons did not change")
    XCTAssertTrue(wait(upTo: 30) { element("add-sample-5").exists }, "the row did not fill")
    capture("two pictures, the controls with both buttons")
    closeTheControls()

    add("sample-5", making: 3)
    add("sample-6", making: 4)
    turnOnOrSwitch("control-landing", pictures: 4)
    try await aroundTheLanding("four pictures")
  }

  func testFourPicturesWithTheLargestTextAndIncreaseContrast() async throws {
    app.launchArguments += ["-AATTextSize", "largest", "-AATContrast", "YES"]
    try await openTwoLandingLaunches()
    turnOnOrSwitch("control-landTogether")
    add("sample-5", making: 3)
    add("sample-6", making: 4)
    turnOnOrSwitch("control-landing", pictures: 4)
    nextMoment(reaching: -10)
    XCTAssertTrue(wait(upTo: 30) { sharedClockSays.hasSuffix("after landing") }, "the clock says \(sharedClockSays)")
    capture("largest text and increase contrast, four pictures, after the landing")
  }

  func testTheLongestClockWithTheLargestTextAndIncreaseContrast() async throws {
    app.launchArguments += ["-AATTextSize", "largest", "-AATContrast", "YES"]
    try await openTwoLandingLaunches()
    turnOnOrSwitch("control-landTogether")
    nextMoment(reaching: -10)
    XCTAssertTrue(wait(upTo: 30) { sharedClockSays.hasSuffix("after landing") }, "the clock says \(sharedClockSays)")
    nextMoment(reaching: 2880)
    XCTAssertTrue(wait(upTo: 30) { sharedClockSays.hasSuffix("after landing") }, "the clock says \(sharedClockSays)")
    capture("largest text and increase contrast, two pictures, 48 minutes after the landing")
  }

  private func aroundTheLanding(_ name: String) async throws {
    nextMoment(reaching: -10)
    capture("\(name), before the landing")
    XCTAssertTrue(wait(upTo: 30) { sharedClockSays == "Landing" }, "the clock never said Landing: \(sharedClockSays)")
    capture("\(name), at the landing")
    XCTAssertTrue(wait(upTo: 30) { sharedClockSays.hasSuffix("after landing") }, "the clock says \(sharedClockSays)")
    capture("\(name), after the landing")
  }
}
