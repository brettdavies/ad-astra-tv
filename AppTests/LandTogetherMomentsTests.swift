import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LandTogetherMomentsTests: XCTestCase {
  private func started() async throws -> TogetherRig {
    let rig = try await TogetherRig.make(showing: [LandFlights.a, LandFlights.b], test: self)
    await rig.land()
    return rig
  }

  func testNextMomentGoesToTenSecondsBeforeTheLandingOfEveryPictureNotTheirLiftoffs() async throws {
    let rig = try await started()
    await rig.perform(.nextMoment)
    XCTAssertEqual(rig.fake("a").starts.count, 2)
    XCTAssertEqual(rig.lastStart("a")?.seconds, rig.placeAtLanding("a", -10))
    XCTAssertEqual(rig.lastStart("b")?.seconds, rig.placeAtLanding("b", -10))
  }

  func testEachPictureShowsItsOwnLandingNameForTwentySecondsUnderItself() async throws {
    let rig = try await started()
    await rig.perform(.nextMoment)
    await rig.play(11)
    XCTAssertEqual(rig.together.readout.names["a"], "Booster Catch")
    XCTAssertEqual(rig.together.readout.names["b"], "Booster Splashdown")
    await rig.play(20)
    XCTAssertNil(rig.together.readout.names["a"])
    XCTAssertNil(rig.together.readout.names["b"])
  }

  func testNextMomentTakesTheEarliestMomentAcrossThePicturesEachFromItsOwnLanding() async throws {
    let rig = try await started()
    await rig.perform(.nextMoment)
    await rig.play(11)
    await rig.perform(.nextMoment)
    XCTAssertEqual(rig.lastStart("a")?.seconds, rig.placeAtLanding("a", 2610))
    XCTAssertEqual(rig.lastStart("b")?.seconds, rig.placeAtLanding("b", 2610))
  }

  func testLiftoffIsBeforeTheLandingNotAMomentAheadOfIt() async throws {
    let rig = try await started()
    rig.model.openControls(.first)
    XCTAssertTrue(rig.model.controls.buttons.contains(.nextMoment))
    await rig.play(30)
    XCTAssertEqual(rig.landingClock("a"), -30, accuracy: 0.001)
    XCTAssertNil(rig.together.readout.names["a"], "no name shows a minute before the landing")
  }

  func testNextMomentIsNotOfferedOnceNoMomentIsMoreThanTenSecondsAhead() async throws {
    let rig = try await started()
    for _ in 0 ..< 3 {
      await rig.perform(.nextMoment)
      await rig.play(11)
    }
    rig.model.openControls(.first)
    XCTAssertFalse(rig.model.controls.buttons.contains(.nextMoment))
  }
}
