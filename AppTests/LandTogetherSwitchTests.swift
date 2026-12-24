import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LandTogetherSwitchTests: XCTestCase {
  private func started(_ shown: [Flight] = [LandFlights.a, LandFlights.b]) async throws -> TogetherRig {
    try await TogetherRig.make(showing: shown, test: self)
  }

  func testSwitchingFromLaunchToLandLinesTheSamePicturesUpOnTheirLandings() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(100)
    await rig.perform(.landTogether)
    XCTAssertTrue(rig.together.isOn)
    XCTAssertEqual(rig.together.mode, .land(.booster))
    XCTAssertEqual(rig.fake("a").starts.count, 2)
    XCTAssertEqual(rig.lastStart("a"), FakePlayer.Start(seconds: 3156, hostTime: 1101, waited: false))
    XCTAssertEqual(rig.lastStart("b"), FakePlayer.Start(seconds: 3292, hostTime: 1101, waited: false))
    XCTAssertEqual(rig.together.readout.text, "Landing in 1:00")
    rig.model.openControls(.first)
    XCTAssertEqual(rig.model.controls.selectedButton, .landTogether)
    XCTAssertEqual(rig.model.controls.buttons, [.launchTogether, .landTogether, .landing, .nextMoment, .remove])
  }

  func testSwitchingFromLandToLaunchLinesTheSamePicturesUpOnTheirLiftoffs() async throws {
    let rig = try await started()
    await rig.land()
    await rig.play(100)
    await rig.perform(.launchTogether)
    XCTAssertTrue(rig.together.isOn)
    XCTAssertEqual(rig.together.mode, .launch)
    XCTAssertEqual(rig.fake("a").starts.count, 2)
    XCTAssertEqual(rig.lastStart("a"), FakePlayer.Start(seconds: 2786, hostTime: 1101, waited: false))
    XCTAssertEqual(rig.lastStart("b"), FakePlayer.Start(seconds: 2942, hostTime: 1101, waited: false))
    XCTAssertEqual(rig.together.readout.text, "T-0:30")
    XCTAssertEqual(rig.together.readout.label, "Launch clock")
    rig.model.openControls(.first)
    XCTAssertEqual(rig.model.controls.selectedButton, .launchTogether)
    XCTAssertEqual(rig.model.controls.buttons, [.launchTogether, .landTogether, .liftoff, .nextMoment, .remove])
  }

  func testPressingTheModeInUseTurnsItOffInBothModes() async throws {
    let rig = try await started()
    await rig.land()
    await rig.perform(.landTogether)
    XCTAssertFalse(rig.together.isOn)
    await rig.turnOn()
    XCTAssertEqual(rig.together.mode, .launch)
    await rig.perform(.launchTogether)
    XCTAssertFalse(rig.together.isOn)
    XCTAssertFalse(rig.together.readout.isVisible)
  }

  func testAModeAPictureCannotTakePartInIsNotShownAndDoesNothing() async throws {
    let rig = try await started([Flights.a, LandFlights.b])
    rig.model.openControls(.first)
    XCTAssertTrue(rig.model.controls.buttons.contains(.launchTogether))
    XCTAssertFalse(rig.model.controls.buttons.contains(.landTogether))
    await rig.perform(.landTogether)
    XCTAssertFalse(rig.together.isOn)
    await rig.turnOn()
    rig.model.openControls(.first)
    XCTAssertEqual(rig.model.controls.buttons, [.launchTogether, .liftoff, .nextMoment, .remove])
    let starts = rig.fake("a").starts.count
    await rig.perform(.landTogether)
    XCTAssertEqual(rig.together.mode, .launch)
    XCTAssertEqual(rig.fake("a").starts.count, starts)
  }

  func testTurningOnInAModeThePicturesCannotShareDoesNothing() async throws {
    let rig = try await started([Flights.a, LandFlights.b])
    rig.together.turnOn(.land(.booster))
    XCTAssertFalse(rig.together.isOn)
    XCTAssertEqual(rig.together.mode, .launch)
  }

  func testSwitchingKeepsEveryPictureOnTheScreenAndPlaying() async throws {
    let rig = try await started([LandFlights.a, LandFlights.b, LandFlights.c])
    await rig.turnOn()
    let order = rig.model.tiles.map(\.id)
    await rig.perform(.landTogether)
    await rig.perform(.launchTogether)
    XCTAssertEqual(rig.model.tiles.map(\.id), order)
    for id in ["a", "b", "c"] { XCTAssertTrue(rig.fake(id).wantsToPlay, id) }
    XCTAssertEqual(rig.lastStart("a")?.hostTime, rig.lastStart("c")?.hostTime)
  }
}
