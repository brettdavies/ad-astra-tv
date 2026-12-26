import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LaunchTogetherZeroTests: XCTestCase {
  private func started(_ shown: [Flight] = [Flights.a, Flights.b]) async throws -> TogetherRig {
    try await TogetherRig.make(showing: shown, test: self)
  }

  func testStampsThatAreOffAtTheStartButRightAtTheZeroReachTheZeroAtTheSameHostTime() async throws {
    let rig = try await started()
    let lead = Flights.a.leadIn
    rig.fake("a").dateShift = { position in position < lead - 1 ? 0.04 : 0 }
    rig.setHost("a", 500)
    rig.setHost("b", 777)
    await rig.turnOn()
    let first = try XCTUnwrap(rig.lastStart("a"))
    let second = try XCTUnwrap(rig.lastStart("b"))
    XCTAssertEqual(first.seconds + 30, Flights.a.leadIn, accuracy: 1e-6)
    XCTAssertEqual(second.seconds + 30, Flights.b.leadIn, accuracy: 1e-6)
    XCTAssertEqual(first.hostTime, second.hostTime)
  }

  func testAGapBetweenTheZeroAndTheTargetIsPlacedByTheDate() async throws {
    let rig = try await started()
    let gap = Flights.a.leadIn + 99.5
    rig.fake("a").dateShift = { position in position >= gap ? 140 : 0 }
    await rig.turnOn()
    await rig.play(80)
    await rig.perform(.nextMoment)
    XCTAssertEqual(try XCTUnwrap(rig.lastStart("a")).seconds, Flights.a.leadIn + 100, accuracy: 0.01)
    XCTAssertEqual(try XCTUnwrap(rig.lastStart("b")).seconds, rig.place("b", atClock: 240), accuracy: 0.01)
    XCTAssertEqual(try XCTUnwrap(rig.together.clock(of: rig.tile("a"))), 240, accuracy: 0.01)
    await rig.play(10)
    XCTAssertEqual(rig.startsCount("a"), 2)
    XCTAssertEqual(rig.startsCount("b"), 2)
  }

  func testAZeroThatCannotBeReachedLeavesThePictureToTheDatesWay() async throws {
    let rig = try await started()
    rig.fake("b").seekFailures = DateSeeker.corrections + 2
    await rig.turnOn()
    XCTAssertNil(rig.together.zeros["b"])
    XCTAssertNotNil(rig.together.zeros["a"])
    XCTAssertEqual(rig.lastStart("b")?.seconds, 2942)
    XCTAssertEqual(rig.lastStart("a")?.seconds, 2786)
    XCTAssertNotEqual(rig.tile("b").phase, .reconnecting)
  }

  func testAFinerAimThatFindsNothingStillLetsTheDatesWayTryAgainAtTheOldTolerance() async throws {
    let rig = try await started()
    rig.fake("b").seekFailures = 2 * (DateSeeker.corrections + 2)
    await rig.turnOn()
    XCTAssertEqual(rig.lastStart("b")?.seconds, 2942)
    XCTAssertNotEqual(rig.tile("b").phase, .reconnecting)
  }

  func testTheDatesWayStillAcceptsAHalfSecondMissWhenTheFinerAimCannotBeReached() async throws {
    let rig = try await started()
    let target = Flights.b.leadIn - 30
    rig.fake("b").dateShift = { position in
      if position < 1 { return 0 }
      return abs(position - target) < 0.001 ? 0.5 : target + 2 - position
    }
    await rig.turnOn()
    XCTAssertNil(rig.together.zeros["b"])
    XCTAssertEqual(try XCTUnwrap(rig.lastStart("b")).seconds, target - 0.5, accuracy: 0.001)
    XCTAssertNotEqual(rig.tile("b").phase, .reconnecting)
  }

  func testAZeroForAnotherDateOrAnotherPlayerIsNotUsedAndIsMappedAgain() async throws {
    let rig = try await started()
    await rig.turnOn()
    let kept = try XCTUnwrap(rig.together.zeros["a"])
    XCTAssertEqual(kept.date, Flights.a.liftoff)
    XCTAssertEqual(kept.position, Flights.a.leadIn, accuracy: 1e-6)
    XCTAssertEqual(try XCTUnwrap(rig.together.zeroPosition(of: rig.tile("a"))), Flights.a.leadIn, accuracy: 1e-6)
    rig.together.zeros["a"] = LaunchTogether.Zero(date: kept.date.addingTimeInterval(1), position: 1, player: kept.player)
    XCTAssertNil(rig.together.zeroPosition(of: rig.tile("a")))
    let other = FakePlayer()
    rig.together.zeros["a"] = LaunchTogether.Zero(date: kept.date, position: 1, player: other)
    XCTAssertNil(rig.together.zeroPosition(of: rig.tile("a")))
    let jumps = rig.fake("a").dateTargets.count
    await rig.perform(.liftoff)
    XCTAssertEqual(rig.fake("a").dateTargets.count, jumps + 1)
    XCTAssertEqual(try XCTUnwrap(rig.together.zeroPosition(of: rig.tile("a"))), Flights.a.leadIn, accuracy: 1e-6)
    XCTAssertEqual(rig.lastStart("a")?.seconds, 2786)
  }

  func testTheAgainButtonAndNextMomentUseTheKeptZeroAndJumpByNoDate() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(130)
    let jumps = (rig.fake("a").dateTargets.count, rig.fake("b").dateTargets.count)
    await rig.perform(.nextMoment)
    await rig.perform(.liftoff)
    XCTAssertEqual(rig.fake("a").dateTargets.count, jumps.0)
    XCTAssertEqual(rig.fake("b").dateTargets.count, jumps.1)
    XCTAssertEqual(rig.startsCount("a"), 3)
    XCTAssertEqual(rig.lastStart("a")?.seconds, 2786)
    XCTAssertEqual(rig.lastStart("b")?.seconds, 2942)
  }

  func testTurningItOffClearsEveryKeptZero() async throws {
    let rig = try await started()
    await rig.turnOn()
    XCTAssertEqual(rig.together.zeros.count, 2)
    await rig.perform(.remove)
    XCTAssertTrue(rig.together.zeros.isEmpty)
  }

  func testTurningItOffWhileAZeroIsBeingMappedStartsNothingAndKeepsNoZero() async throws {
    let rig = try await started()
    let once = rig.onDateJump(of: "b") { [together = rig.together] _ in together.turnOff() }
    await rig.turnOn()
    XCTAssertTrue(once.fired)
    XCTAssertFalse(rig.together.isOn)
    XCTAssertTrue(rig.together.zeros.isEmpty)
    XCTAssertTrue(rig.fake("a").starts.isEmpty)
    XCTAssertTrue(rig.fake("b").starts.isEmpty)
  }

  func testRemovingAPictureWhileItsOwnZeroIsBeingMappedStartsTheOthersWithoutIt() async throws {
    let rig = try await started([Flights.a, Flights.b, Flights.c])
    let gone = rig.fake("a")
    let once = rig.onDateJump(of: "a") { [model = rig.model] _ in model.performLater(.remove) }
    await rig.turnOn()
    XCTAssertTrue(once.fired)
    XCTAssertEqual(Set(rig.model.tiles.map(\.id)), ["b", "c"])
    XCTAssertTrue(rig.together.isOn)
    XCTAssertTrue(gone.starts.isEmpty)
    XCTAssertEqual(rig.startsCount("b"), 1)
    XCTAssertEqual(rig.startsCount("c"), 1)
    XCTAssertEqual(rig.lastStart("b")?.hostTime, rig.lastStart("c")?.hostTime)
  }

  func testAPictureThatGetsANewPlayerWhileItsZeroIsBeingMappedIsMovedOnlyByTheNewJob() async throws {
    let rig = try await started()
    let replacement = FakePlayer()
    replacement.dateOrigin = Flights.b.origin
    replacement.duration = Double(Flights.b.duration)
    replacement.hostTime = 1000
    let once = rig.onDateJump(of: "b") { [together = rig.together, tile = rig.tile("b")] _ in
      tile.adopt(replacement)
      together.joined(tile)
    }
    await rig.turnOn()
    XCTAssertTrue(once.fired)
    XCTAssertEqual(replacement.dateTargets.count, 1, "the superseded job moved the new player too")
    XCTAssertEqual(replacement.seekTargets.count, 1, "the superseded job moved the new player too")
    XCTAssertEqual(replacement.starts.count, 1)
    XCTAssertEqual(replacement.starts.last?.seconds, 2942)
    XCTAssertEqual(rig.startsCount("a"), 1)
  }

  func testTheClockReadsTheTargetWhileTheZerosAreBeingMapped() async throws {
    let rig = try await started()
    let once = rig.onDateJump(of: "a") { [together = rig.together] once in
      together.tick()
      once.seen = together.readout.text
    }
    await rig.turnOn()
    XCTAssertTrue(once.fired)
    XCTAssertEqual(once.seen, "Liftoff in 0:30")
    XCTAssertEqual(rig.together.readout.text, "Liftoff in 0:30")
  }
}
