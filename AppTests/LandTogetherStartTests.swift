import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LandTogetherStartTests: XCTestCase {
  private func started(_ shown: [Flight] = [LandFlights.a, LandFlights.b], also: [Flight] = []) async throws -> TogetherRig {
    try await TogetherRig.make(showing: shown, also: also, test: self)
  }

  func testEveryPictureStartsSixtySecondsBeforeItsOwnLandingAtOneHostTime() async throws {
    let rig = try await started()
    rig.setHost("a", 500)
    rig.setHost("b", 777)
    await rig.land()
    XCTAssertTrue(rig.together.isOn)
    XCTAssertEqual(rig.together.mode, .land(.booster))
    XCTAssertEqual(rig.fake("a").starts, [FakePlayer.Start(seconds: 3156, hostTime: 501, waited: false)])
    XCTAssertEqual(rig.fake("b").starts, [FakePlayer.Start(seconds: 3292, hostTime: 501, waited: false)])
  }

  func testTheClockCountsDownToTheLandingAndNamesItsOwnWords() async throws {
    let rig = try await started()
    await rig.land()
    XCTAssertEqual(rig.landingClock("a"), -60, accuracy: 0.001)
    XCTAssertEqual(rig.landingClock("b"), -60, accuracy: 0.001)
    XCTAssertTrue(rig.together.readout.isVisible)
    XCTAssertEqual(rig.together.readout.text, "Landing in 1:00")
    XCTAssertEqual(rig.together.readout.spoken, "Landing in 1 minute")
    XCTAssertEqual(rig.together.readout.label, "Landing clock")
    await rig.play(60)
    XCTAssertEqual(rig.together.readout.text, "Landing")
    XCTAssertEqual(rig.together.readout.spoken, "Landing")
    await rig.play(12)
    XCTAssertEqual(rig.together.readout.text, "0:12 after landing")
    XCTAssertEqual(rig.together.readout.spoken, "12 seconds after landing")
  }

  func testLandingStartsEveryPictureAgainSixtySecondsBeforeItsLanding() async throws {
    let rig = try await started()
    await rig.land()
    await rig.play(100)
    await rig.perform(.landing)
    XCTAssertEqual(rig.fake("a").starts.count, 2)
    XCTAssertEqual(rig.lastStart("a"), FakePlayer.Start(seconds: 3156, hostTime: 1101, waited: false))
    XCTAssertEqual(rig.lastStart("b"), FakePlayer.Start(seconds: 3292, hostTime: 1101, waited: false))
  }

  func testTheStartNeverGoesBeforeTheShortestLeadIn() async throws {
    let near = Flight(id: "s", leadIn: 12, hoursAgo: 4, landings: [("Booster Landing", 30)])
    let rig = try await started([LandFlights.a, near])
    await rig.land()
    XCTAssertEqual(rig.lastStart("s")?.seconds, 0)
    XCTAssertEqual(rig.lastStart("a")?.seconds, rig.placeAtLanding("a", -42))
  }

  func testPressingLandTogetherAgainTurnsItOffAndLeavesEveryPicturePlayingWhereItIs() async throws {
    let rig = try await started()
    await rig.land()
    await rig.play(50)
    let place = rig.fake("a").position
    await rig.perform(.landTogether)
    XCTAssertFalse(rig.together.isOn)
    XCTAssertEqual(rig.together.mode, .launch)
    XCTAssertEqual(rig.fake("a").position, place)
    XCTAssertTrue(rig.fake("a").wantsToPlay)
    XCTAssertFalse(rig.together.readout.isVisible)
    XCTAssertEqual(rig.fake("a").starts.count, 1)
  }

  func testTheControlsHoldBothModesWithTheCheckOnLandTogetherThenLandingAndTheRest() async throws {
    let rig = try await started([LandFlights.a, LandFlights.b, LandFlights.c])
    rig.model.openControls(.first)
    XCTAssertTrue(rig.model.controls.buttons.starts(with: [.two, .upToFour, .launchTogether, .landTogether]))
    await rig.land()
    rig.model.moved(to: "b")
    rig.model.openControls(.first)
    XCTAssertEqual(
      rig.model.controls.buttons, [.launchTogether, .landTogether, .landing, .nextMoment, .makeLarge, .remove]
    )
    XCTAssertEqual(rig.model.controls.selectedButton, .landTogether)
  }
}
