import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LandTogetherWatchTests: XCTestCase {
  private func started(
    _ shown: [Flight] = [LandFlights.a, LandFlights.b], also: [Flight] = [LandFlights.e]
  ) async throws -> TogetherRig {
    let rig = try await TogetherRig.make(showing: shown, also: also, test: self)
    await rig.land()
    await rig.play(60)
    return rig
  }

  func testAVideoThatJoinsWhileTheStartIsBeingPreparedIsStartedSixtySecondsBeforeItsLanding() async throws {
    let rig = try await TogetherRig.make(showing: [LandFlights.a, LandFlights.b], also: [LandFlights.e], test: self)
    rig.fake("b").prerollHangs = true
    await rig.land()
    try await rig.add(LandFlights.e)
    await rig.rig.advance(10)
    XCTAssertEqual(rig.together.mode, .land(.booster))
    XCTAssertEqual(rig.startsCount("e"), 1)
    XCTAssertEqual(rig.lastStart("e")?.seconds, rig.placeAtLanding("e", -60))
    XCTAssertEqual(rig.lastStart("e")?.hostTime, rig.lastStart("a")?.hostTime)
  }

  func testAVideoThatJoinsWhileTheOthersPlayFollowsTheirClockFromItsOwnLanding() async throws {
    let rig = try await started()
    try await rig.add(LandFlights.e)
    await rig.rig.advance(10)
    XCTAssertEqual(rig.startsCount("e"), 1)
    XCTAssertEqual(rig.landingClock("e"), rig.landingClock("a"), accuracy: 3)
    XCTAssertEqual(rig.together.mode, .land(.booster))
  }

  func testRemovingOneOfThreeKeepsTheModeAndTheOthersWhereTheyAre() async throws {
    let rig = try await started([LandFlights.a, LandFlights.b, LandFlights.c], also: [])
    rig.model.openControls(.first)
    await rig.perform(.remove)
    XCTAssertTrue(rig.together.isOn)
    XCTAssertEqual(rig.together.mode, .land(.booster))
    XCTAssertEqual(rig.model.tiles.count, 2)
    XCTAssertTrue(rig.together.readout.isVisible)
  }

  func testRemovingDownToOnePictureTurnsItOffAndTheModeGoesBackToLaunch() async throws {
    let rig = try await started(also: [])
    rig.model.openControls(.first)
    await rig.perform(.remove)
    XCTAssertFalse(rig.together.isOn)
    XCTAssertEqual(rig.together.mode, .launch)
  }

  func testPausingStopsEveryPictureAndPlayingAgainKeepsTheLandingClock() async throws {
    let rig = try await started()
    await rig.play(5)
    let before = rig.landingClock("a")
    rig.model.togglePlayPause()
    await settle()
    XCTAssertFalse(rig.fake("a").wantsToPlay)
    XCTAssertFalse(rig.fake("b").wantsToPlay)
    rig.model.togglePlayPause()
    await settle()
    XCTAssertTrue(rig.fake("a").wantsToPlay)
    XCTAssertEqual(rig.landingClock("a"), before, accuracy: 0.5)
    XCTAssertEqual(rig.together.mode, .land(.booster))
  }

  func testAStallHoldsTheOthersAndTheModeSurvivesIt() async throws {
    let rig = try await started()
    rig.fake("b").prerollHangs = true
    await rig.stall("b")
    XCTAssertEqual(rig.together.holding, "b")
    XCTAssertFalse(rig.fake("a").wantsToPlay)
    await rig.rig.advance(10)
    XCTAssertNil(rig.together.holding)
    XCTAssertTrue(rig.fake("a").wantsToPlay)
    XCTAssertEqual(rig.together.mode, .land(.booster))
    XCTAssertTrue(rig.together.isOn)
  }

  func testAPictureThatEndsTenSecondsAfterItsLandingSaysEndedAndTheOthersGoOn() async throws {
    let short = Flight(
      id: "s", leadIn: 2000, hoursAgo: 4, duration: 2410, events: [("Max Q", 58)], landings: [("Booster Landing", 400)]
    )
    let rig = try await started([LandFlights.a, short], also: [])
    await rig.play(10)
    rig.fake("s").send(.ended)
    await settle()
    XCTAssertEqual(rig.tile("s").phase, .ended)
    XCTAssertTrue(rig.fake("a").wantsToPlay)
    XCTAssertTrue(rig.together.isOn)
  }

  func testAMomentPastTheEndOfAShorterPictureEndsItInsteadOfJumping() async throws {
    let short = Flight(
      id: "s", leadIn: 2000, hoursAgo: 4, duration: 2410, events: [("Max Q", 58)], landings: [("Booster Landing", 400)]
    )
    let rig = try await started([LandFlights.a, short], also: [])
    await rig.perform(.nextMoment)
    XCTAssertEqual(rig.tile("s").phase, .ended)
    XCTAssertEqual(rig.startsCount("s"), 1)
    XCTAssertEqual(rig.startsCount("a"), 2)
    XCTAssertEqual(rig.lastStart("a")?.seconds, rig.placeAtLanding("a", 2890))
  }
}
