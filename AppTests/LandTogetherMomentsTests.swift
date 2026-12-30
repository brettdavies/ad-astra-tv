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
    XCTAssertEqual(rig.movesByTheApp, 2)
    XCTAssertEqual(rig.fake("a").position, rig.placeAtLanding("a", -10), accuracy: 0.001)
    XCTAssertEqual(rig.fake("b").position, rig.placeAtLanding("b", -10), accuracy: 0.001)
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
    XCTAssertEqual(rig.fake("a").position, rig.placeAtLanding("a", 2610), accuracy: 0.001)
    XCTAssertEqual(rig.fake("b").position, rig.placeAtLanding("b", 2610), accuracy: 0.001)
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

  func testTheEventNextMomentWentToIsNamedAndSpokenUntilItHappensThroughPauseAndNotAfterStartingAgain() async throws {
    let rig = try await started()
    var spoken: [String] = []
    rig.model.announce = { spoken.append($0) }
    rig.model.openControls(.first)
    await rig.perform(.nextMoment)
    let coming = ["a": "Next: Booster Catch", "b": "Next: Booster Splashdown"]
    XCTAssertEqual(rig.together.readout.names, coming)
    XCTAssertEqual(spoken, ["Next: Booster Catch, Booster Splashdown"])
    rig.model.togglePlayPause()
    await rig.rig.tick(3)
    XCTAssertEqual(rig.together.readout.names, coming)
    rig.model.togglePlayPause()
    await rig.play(11)
    XCTAssertEqual(rig.together.readout.names, ["a": "Booster Catch", "b": "Booster Splashdown"])

    await rig.perform(.landing)
    await rig.play(52)
    XCTAssertEqual(rig.together.readout.names, [:], "a press from before the start came back")
  }
}
