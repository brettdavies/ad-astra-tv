import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LaunchTogetherStartTests: XCTestCase {
  private func started(_ shown: [Flight] = [Flights.a, Flights.b]) async throws -> TogetherRig {
    try await TogetherRig.make(showing: shown, test: self)
  }

  func testEveryVideoStartsThirtySecondsBeforeItsOwnLiftoffWithOneMovedAndAllPlaying() async throws {
    let rig = try await started()
    await rig.turnOn()
    XCTAssertTrue(rig.together.isOn)
    XCTAssertEqual(rig.clock("a"), -30, accuracy: 0.001)
    XCTAssertEqual(rig.clock("b"), -30, accuracy: 0.001)
    XCTAssertTrue(["a", "b"].allSatisfy { rig.fake($0).wantsToPlay && rig.tile($0).showsPicture })
    XCTAssertEqual(rig.movesByTheApp, 1)
    XCTAssertTrue(rig.together.readout.isVisible)
    XCTAssertEqual(rig.together.readout.text, "Liftoff in 0:30")
  }

  func testAModeLoadsThePlainStreamAlsoOfAVideoWithACaptionedOne() async throws {
    var captioned = Flights.b
    captioned.hasCaptions = true
    let rig = try await started([Flights.a, captioned])
    await rig.turnOn()
    XCTAssertNotNil(rig.tile("b").video.captionedStreamURL)
    XCTAssertEqual(rig.fake("b").loaded?.url, rig.tile("b").video.streamURL)
    XCTAssertEqual(rig.fake("b").fixedPoint, FixedPoint(date: captioned.liftoff, clock: 0))
  }

  func testAStillCoversEveryVideoUntilItIsLoaded() async throws {
    let rig = try await started()
    rig.fake("b").loadHangs = true
    await rig.turnOn()
    XCTAssertTrue(["a", "b"].allSatisfy { !rig.tile($0).showsPicture && !rig.fake($0).wantsToPlay })
    XCTAssertNotNil(rig.fake("b").group, "it waited to be ready before it joined")
    rig.fake("b").loadHangs = false
    rig.fake("b").send(.ready)
    await settle()
    XCTAssertTrue(["a", "b"].allSatisfy { rig.tile($0).showsPicture && rig.fake($0).wantsToPlay })
  }

  func testAPressDuringTheStartIsWhereTheStartGoes() async throws {
    let rig = try await started()
    rig.fake("b").loadHangs = true
    await rig.turnOn()
    rig.together.nextMoment()
    rig.fake("b").loadHangs = false
    rig.fake("b").send(.ready)
    await settle()
    XCTAssertEqual(rig.clock("a"), -20, accuracy: 0.001)
    XCTAssertEqual(rig.clock("b"), -20, accuracy: 0.001)
  }

  func testLiftoffGoesThirtySecondsBeforeLiftoffAgainAndPlays() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(100)
    rig.model.togglePlayPause()
    await rig.perform(.liftoff)
    XCTAssertEqual(rig.clock("a"), -30, accuracy: 0.001)
    XCTAssertEqual(rig.clock("b"), -30, accuracy: 0.001)
    XCTAssertTrue(["a", "b"].allSatisfy { rig.fake($0).wantsToPlay })
    XCTAssertEqual(rig.movesByTheApp, 2)
  }

  func testTheStartNeverGoesBeforeTheShortestLeadIn() async throws {
    let short = Flight(id: "s", leadIn: 12, hoursAgo: 4)
    let rig = try await started([Flights.a, short])
    await rig.turnOn()
    XCTAssertEqual(rig.clock("a"), -12, accuracy: 0.001)
    XCTAssertEqual(rig.fake("s").position, 0, accuracy: 0.001)
  }

  func testNextMomentGoesToTenSecondsBeforeTheEarliestMomentAcrossThePictures() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(130)
    XCTAssertEqual(rig.clock("a"), 100, accuracy: 0.001)
    await rig.perform(.nextMoment)
    XCTAssertEqual(rig.clock("a"), 240, accuracy: 0.001)
    XCTAssertEqual(rig.clock("b"), 240, accuracy: 0.001)
  }

  func testARecordingWhoseClockJumpsIsLoadedAgainAloneForEachPress() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(30)
    rig.fake("a").dateShift = { $0 >= 2850 ? 20 : 0 }

    await rig.perform(.nextMoment)
    XCTAssertEqual(rig.fake("a").fixedPoint?.clock, 58)
    XCTAssertEqual(rig.fake("b").fixedPoint?.clock, 0)
    XCTAssertEqual(rig.fake("a").position, 2796 + 48, accuracy: 0.001)
    XCTAssertEqual(rig.fake("b").position, 2972 + 48, accuracy: 0.001)
    XCTAssertNotNil(rig.fake("a").group)
    XCTAssertTrue(rig.fake("a").group === rig.fake("b").group)

    await rig.perform(.liftoff)
    XCTAssertEqual(rig.fake("a").fixedPoint?.clock, 0)
    XCTAssertEqual(rig.fake("a").position, 2786, accuracy: 0.001)
  }

  func testARecordingHalfASecondOffIsNotLoadedAgain() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(30)
    rig.fake("a").dateShift = { $0 >= 2850 ? 0.5 : 0 }
    await rig.perform(.nextMoment)
    XCTAssertEqual(rig.clock("b"), 48, accuracy: 0.001)
    XCTAssertEqual(rig.fake("a").fixedPoint?.clock, 0)
  }

  func testAPressWhileAVideoLoadsChecksTheOnesAlreadyLoaded() async throws {
    let rig = try await started()
    rig.fake("a").dateShift = { $0 >= 2850 ? 20 : 0 }
    rig.fake("b").loadHangs = true
    await rig.turnOn()
    await rig.perform(.nextMoment)
    await rig.perform(.nextMoment)
    XCTAssertEqual(rig.fake("a").fixedPoint?.clock, 58)
  }

  func testLiftoffAfterNextMomentWhileEveryVideoStillLoadsAgain() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(30)
    for id in ["a", "b"] {
      let lead = rig.place(id, atClock: 0)
      rig.fake(id).dateShift = { $0 >= lead + 34 ? 20 : 0 }
      rig.fake(id).loadHangs = true
    }
    await rig.perform(.nextMoment)
    XCTAssertNotNil(rig.together.sharedClock, "the clock went while all load again")
    XCTAssertNil(rig.together.group.lead, "a press would go to a video that is not ready")
    await rig.perform(.liftoff)
    for id in ["a", "b"] {
      rig.fake(id).loadHangs = false
      rig.fake(id).send(.ready)
    }
    await rig.rig.advance(1.1)
    XCTAssertEqual(rig.clock("a"), -30, accuracy: 0.001)
    XCTAssertEqual(rig.clock("b"), -30, accuracy: 0.001)
  }

  func testNextMomentIsNotOfferedOnceNoMomentIsMoreThanTenSecondsAhead() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(30 + 389 - 10)
    rig.model.openControls(.first)
    XCTAssertFalse(rig.model.controls.buttons.contains(.nextMoment))
    let before = rig.movesByTheApp
    await rig.perform(.nextMoment)
    XCTAssertEqual(rig.movesByTheApp, before)
  }

  func testAJumpPastAVideosEndEndsItInsteadOfJumping() async throws {
    let short = Flight(id: "s", leadIn: 2000, hoursAgo: 4, duration: 2200)
    let rig = try await started([Flights.a, short])
    await rig.turnOn()
    await rig.play(130)
    await rig.perform(.nextMoment)
    XCTAssertEqual(rig.tile("s").phase, .ended)
    XCTAssertNil(rig.fake("s").group, "the ended video stayed in the group")
    XCTAssertEqual(rig.clock("a"), 379, accuracy: 0.001)
    XCTAssertEqual(rig.clock("s"), 100, accuracy: 0.001)
  }

  func testRemovingDownToOneTurnsItOffAndLeavesThatPicturePlayingWhereItIs() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(50)
    let place = rig.fake("b").position
    await rig.perform(.remove)
    XCTAssertFalse(rig.together.isOn)
    XCTAssertEqual(rig.fake("b").position, place)
    XCTAssertTrue(rig.fake("b").wantsToPlay)
    XCTAssertNil(rig.fake("b").group)
    XCTAssertFalse(rig.together.readout.isVisible)
  }

  func testWhileItIsOnNoPlaceIsSavedAndFiveMinutesAfterTurningItOffTheyAre() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(600)
    XCTAssertNil(rig.rig.places.place(for: "a"))
    XCTAssertNil(rig.rig.places.place(for: "b"))
    await rig.perform(.remove)
    await rig.play(250)
    XCTAssertNil(rig.rig.places.place(for: "b"))
    await rig.play(60)
    XCTAssertEqual(try XCTUnwrap(rig.rig.places.place(for: "b")), rig.fake("b").position, accuracy: 60)
  }

  func testLeavingMultiviewWhileItIsOnSavesNothingForThePictures() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(40)
    rig.model.close()
    XCTAssertNil(rig.rig.places.place(for: "a"))
    XCTAssertNil(rig.rig.places.place(for: "b"))
  }
}

extension TogetherRig {
  func tile(_ id: String) -> TileModel { rig.tile(id) }
}

/// A jump whose videos have to load again.
extension LaunchTogetherStartTests {
  private func jumping(_ ids: [String]) async throws -> TogetherRig {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(30)
    for id in ids {
      let lead = rig.place(id, atClock: 0)
      rig.fake(id).dateShift = { $0 >= lead + 34 ? 20 : 0 }
      rig.fake(id).loadHangs = true
    }
    await rig.perform(.nextMoment)
    return rig
  }

  private func loaded(_ rig: TogetherRig, _ id: String) async {
    rig.fake(id).loadHangs = false
    rig.fake(id).send(.ready)
    await settle()
  }

  func testAJumpThatLoadsVideosAgainMovesAllOnceEveryOneHasLoaded() async throws {
    let rig = try await jumping(["a", "b"])
    var told: [String] = []
    for id in ["a", "b"] { rig.fake(id).log = { told.append("\($0) \(id)") } }
    await loaded(rig, "a")
    XCTAssertFalse(told.contains { $0.hasPrefix("seek") || $0.hasPrefix("play") }, "sent early: \(told)")
    await loaded(rig, "b")
    await rig.rig.advance(0.1)
    // Their own clocks jump by 20 s, so the moment is 20 s earlier in each.
    XCTAssertEqual(rig.clock("a"), 28, accuracy: 0.001)
    XCTAssertEqual(rig.clock("b"), 28, accuracy: 0.001)
  }

  func testAJumpThatLoadsOneVideoAgainWaitsForItWithTheOthers() async throws {
    let rig = try await jumping(["a"])
    XCTAssertEqual(rig.clock("b"), 0, accuracy: 0.001, "the others went ahead")
    await loaded(rig, "a")
    await rig.rig.advance(0.1)
    XCTAssertEqual(rig.clock("b"), 48, accuracy: 0.001)
    XCTAssertEqual(rig.clock("a"), 28, accuracy: 0.001)
  }

  func testFullScreenOnAVideoAJumpWaitsForFreesTheOthers() async throws {
    let rig = try await jumping(["a"])
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    await settle()
    XCTAssertEqual(rig.clock("b"), 48, accuracy: 0.001)
  }

  func testFullScreenOpenedDuringAReloadWaitKeepsItsPlaceAndItsPause() async throws {
    let rig = try await jumping(["a"])
    _ = try XCTUnwrap(rig.model.enterFullScreen("b"))
    rig.set("b", clock: 200)
    rig.fake("b").pause()
    await loaded(rig, "a")
    await rig.rig.advance(0.1)
    XCTAssertEqual(rig.clock("b"), 200, accuracy: 0.001)
    XCTAssertFalse(rig.fake("b").wantsToPlay)
  }

  func testAVideoOutOfDataThatLoadsAgainDoesNotDelayTheJump() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(30)
    let lead = rig.place("b", atClock: 0)
    rig.fake("b").dateShift = { $0 >= lead + 34 ? 20 : 0 }
    rig.fake("b").loadHangs = true
    await rig.stall("b")
    await rig.perform(.nextMoment)
    XCTAssertEqual(rig.clock("a"), 48, accuracy: 0.001)
  }

  func testPlayDuringAReloadWaitResumesTheOnesStillShown() async throws {
    let rig = try await jumping(["a"])
    rig.model.togglePlayPause()
    rig.model.togglePlayPause()
    XCTAssertTrue(rig.fake("b").wantsToPlay)
  }

  func testPlayWhileAStartLoadsPlaysNothing() async throws {
    let rig = try await started()
    rig.fake("b").loadHangs = true
    await rig.turnOn()
    rig.model.togglePlayPause()
    rig.model.togglePlayPause()
    XCTAssertFalse(rig.fake("a").wantsToPlay)
  }

  func testAPauseMadeInFullScreenDuringAReloadWaitStays() async throws {
    let rig = try await jumping(["a"])
    _ = try XCTUnwrap(rig.model.enterFullScreen("b"))
    rig.fake("b").pause()
    rig.model.exitFullScreen()
    await settle()
    await loaded(rig, "a")
    await rig.rig.advance(0.1)
    XCTAssertFalse(["a", "b"].contains { rig.fake($0).wantsToPlay })
  }
}
