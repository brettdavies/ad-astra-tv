import XCTest

@MainActor
final class LandTogetherNamesTests: LaunchTogetherUITestCase {
  func testThreePicturesLineUpAtTheLandingWithTheNameAndTheEventOnTheSmallPictures() async throws {
    try await openTwoLandingLaunches()
    turnOnOrSwitch("control-landTogether")
    add("sample-5", making: 3)
    turnOnOrSwitch("control-landing", pictures: 3)
    nextMoment(reaching: -10)
    XCTAssertTrue(wait(upTo: 30) { sharedClockSays == "Landing" }, "the clock never said Landing: \(sharedClockSays)")
    capture("three pictures, at the landing, the name and the event on a small picture")
  }
}
