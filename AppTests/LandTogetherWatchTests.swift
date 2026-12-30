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
    rig.fake("b").loadHangs = true
    await rig.land()
    try await rig.add(LandFlights.e)
    await rig.rig.advance(10)
    XCTAssertEqual(rig.together.mode, .land(.booster))
    XCTAssertEqual(rig.fake("e").position, rig.placeAtLanding("e", -60), accuracy: 0.001)
    XCTAssertTrue(rig.fake("e").wantsToPlay)
  }

  func testAVideoThatJoinsWhileTheOthersPlayFollowsTheirClockFromItsOwnLanding() async throws {
    let rig = try await started()
    try await rig.add(LandFlights.e)
    await rig.rig.advance(10)
    XCTAssertTrue(rig.fake("e").wantsToPlay)
    XCTAssertEqual(rig.landingClock("e"), rig.landingClock("a"), accuracy: 3)
    XCTAssertEqual(rig.together.mode, .land(.booster))
  }

  func testRemovingOneOfThreeKeepsTheModeAndTheOthersWhereTheyAre() async throws {
    let rig = try await started([LandFlights.a, LandFlights.b, LandFlights.c], also: [])
    let before = rig.model.tiles.map { (id: $0.id, moves: rig.moves($0.id), position: rig.fake($0.id).position) }
    rig.model.openControls(.first)
    await rig.perform(.remove)
    XCTAssertTrue(rig.together.isOn)
    XCTAssertEqual(rig.together.mode, .land(.booster))
    XCTAssertEqual(rig.model.tiles.count, 2)
    XCTAssertTrue(rig.together.readout.isVisible)
    for tile in rig.model.tiles {
      let was = try XCTUnwrap(before.first { $0.id == tile.id })
      XCTAssertEqual(rig.moves(tile.id), was.moves, "\(tile.id) was moved again")
      XCTAssertEqual(rig.fake(tile.id).position, was.position, accuracy: 0.001, "\(tile.id) moved")
    }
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

  func testAMomentPastTheEndOfAShorterPictureEndsItInsteadOfJumping() async throws {
    let short = Flight(
      id: "s", leadIn: 2000, hoursAgo: 4, duration: 2410, events: [("Max Q", 58)], landings: [("Booster Landing", 400)]
    )
    let rig = try await started([LandFlights.a, short], also: [])
    await rig.perform(.nextMoment)
    XCTAssertEqual(rig.tile("s").phase, .ended)
    XCTAssertNil(rig.fake("s").group)
    XCTAssertEqual(rig.fake("a").position, rig.placeAtLanding("a", 2890), accuracy: 0.001)
  }
}
