import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LaunchTogetherTroubleTests: XCTestCase {
  private func started(_ shown: [Flight] = [Flights.a, Flights.b]) async throws -> TogetherRig {
    try await TogetherRig.make(showing: shown, test: self)
  }

  func testAJumpThatFailsTwiceHandsThePictureOverAndTheOthersStartWithoutIt() async throws {
    let rig = try await started()
    rig.fake("b").seeksSucceed = false
    await rig.turnOn()
    await rig.reach(.reconnecting, of: "b")
    XCTAssertEqual(rig.tile("b").phase, .reconnecting)
    XCTAssertTrue(rig.fake("b").starts.isEmpty)
    XCTAssertEqual(rig.lastStart("a")?.seconds, 2786)
    XCTAssertTrue(rig.together.isOn)
  }

  func testAPrerollThatFailsOnceIsTriedAgain() async throws {
    let rig = try await started()
    rig.fake("b").prerollFailures = 1
    await rig.turnOn()
    XCTAssertEqual(rig.lastStart("b")?.seconds, 2942)
    XCTAssertNotEqual(rig.tile("b").phase, .reconnecting)
  }

  func testAPrerollThatFailsTwiceHandsThePictureOver() async throws {
    let rig = try await started()
    rig.fake("b").prerollSucceeds = false
    await rig.turnOn()
    XCTAssertEqual(rig.tile("b").phase, .reconnecting)
    XCTAssertEqual(rig.startsCount("a"), 1)
  }

  func testAPrerollThatNeverReturnsStillStartsTheOthersAtTenSecondsAndHandsItOver() async throws {
    let rig = try await started()
    rig.fake("b").prerollHangs = true
    await rig.turnOn()
    XCTAssertEqual(rig.startsCount("a"), 0)
    await rig.rig.advance(9.9)
    XCTAssertEqual(rig.startsCount("a"), 0)
    await rig.rig.advance(0.2)
    XCTAssertEqual(rig.lastStart("a")?.seconds, 2786)
    XCTAssertEqual(rig.tile("b").phase, .reconnecting)
    XCTAssertTrue(rig.fake("b").starts.isEmpty)
  }

  func testAStalledPictureThatRecoversWithinTenSecondsLetsEveryPictureGoOnTogether() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(60)
    rig.fake("b").prerollFailures = 2
    await rig.stall("b")
    XCTAssertFalse(rig.fake("a").wantsToPlay)
    XCTAssertFalse(rig.fake("b").wantsToPlay)
    await rig.rig.advance(1)
    XCTAssertEqual(rig.startsCount("a"), 1)
    await rig.rig.advance(1)
    XCTAssertEqual(rig.startsCount("a"), 2)
    XCTAssertEqual(rig.startsCount("b"), 2)
    XCTAssertTrue(rig.fake("a").wantsToPlay)
    XCTAssertEqual(rig.lastStart("a")?.hostTime, rig.lastStart("b")?.hostTime)
  }

  func testAStalledPictureThatNeverRecoversIsHandedOverAtTenSecondsAndTheOthersGoOn() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(60)
    rig.fake("b").prerollHangs = true
    await rig.stall("b")
    await rig.rig.advance(9.9)
    XCTAssertFalse(rig.fake("a").wantsToPlay)
    XCTAssertEqual(rig.startsCount("a"), 1)
    await rig.rig.advance(0.2)
    XCTAssertEqual(rig.startsCount("a"), 2)
    XCTAssertTrue(rig.fake("a").wantsToPlay)
    XCTAssertEqual(rig.tile("b").phase, .reconnecting)
    XCTAssertTrue(rig.together.isOn)
  }

  func testAPictureThatComesBackAfterBeingHandedOverJoinsAtTheClockTheOthersHaveReached() async throws {
    let rig = try await started()
    rig.fake("b").seeksSucceed = false
    await rig.turnOn()
    await rig.play(10)
    let candidate = await rig.rig.candidate(3)
    candidate.dateOrigin = Flights.b.origin
    candidate.duration = Double(Flights.b.duration)
    candidate.send(.ready)
    let swapped = await waitUntil { rig.tile("b").player === candidate }
    XCTAssertTrue(swapped, "the new player was never used")
    await settle()
    let leader = rig.clock("a")
    XCTAssertEqual(candidate.starts.last?.seconds ?? 0, rig.place("b", atClock: leader + 1), accuracy: 1e-6)
    XCTAssertEqual(candidate.starts.last?.hostTime, rig.fake("a").hostTime + 1)
    XCTAssertEqual(rig.startsCount("a"), 1)
  }

  func testTryAgainWhileItIsOnBringsBackAPictureThatCannotPlayInStepWithTheOthers() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b, Flights.c], failing: ["c"], test: self)
    await rig.turnOn()
    await rig.play(10)
    XCTAssertEqual(rig.tile("c").phase, .cannotPlay)
    XCTAssertFalse(rig.model.pressed("c"))
    XCTAssertEqual(rig.model.focusRequest?.target, .button(.tryAgain))
    rig.model.performLater(.tryAgain)
    let candidate = await rig.rig.candidate(4)
    candidate.dateOrigin = Flights.c.origin
    candidate.duration = Double(Flights.c.duration)
    candidate.send(.ready)
    let swapped = await waitUntil { rig.tile("c").player === candidate }
    XCTAssertTrue(swapped, "the new player was never used")
    await settle()
    XCTAssertTrue(rig.together.isOn)
    XCTAssertEqual(rig.clock("c"), rig.clock("a") + 1, accuracy: 0.001)
  }

  func testAVideoAddedLaterStartsAtTheClockTheOthersHaveReached() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], also: [Flights.e], test: self)
    await rig.turnOn()
    await rig.play(30 + 392)
    XCTAssertEqual(rig.clock("a"), 392, accuracy: 0.001)
    try await rig.add(Flights.e)
    XCTAssertEqual(rig.clock("e"), 393, accuracy: 0.001)
    XCTAssertEqual(rig.lastStart("e")?.seconds, rig.place("e", atClock: 393))
    XCTAssertEqual(rig.lastStart("e")?.hostTime, rig.fake("a").hostTime + 1)
    XCTAssertEqual(rig.startsCount("a"), 1)
    XCTAssertEqual(rig.startsCount("b"), 1)
  }

  func testReplacingThePictureWithTheSoundAtFourKeepsTheStepOfTheOthers() async throws {
    let rig = try await TogetherRig.make(
      showing: [Flights.a, Flights.b, Flights.c, Flights.d], also: [Flights.e], test: self
    )
    await rig.turnOn()
    await rig.play(100)
    rig.model.openControls(.first)
    await rig.rig.advance(1)
    await rig.perform(.remove)
    XCTAssertEqual(rig.model.tiles.count, 3)
    let sound = try XCTUnwrap(rig.model.soundID)
    XCTAssertNotEqual(sound, "a")
    try await rig.add(Flights.e)
    XCTAssertEqual(rig.model.tiles.count, 4)
    XCTAssertTrue(rig.together.isOn)
    for id in ["b", "c", "d"] { XCTAssertEqual(rig.startsCount(id), 1, "\(id) was moved") }
    XCTAssertEqual(rig.clock("e"), rig.clock(sound) + 1, accuracy: 0.001)
  }

  func testDroppingBelowTwoPicturesTurnsItOffAndLeavesTheLastOnePlaying() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(20)
    await rig.perform(.remove)
    XCTAssertFalse(rig.together.isOn)
    XCTAssertEqual(rig.model.tiles.map(\.id), ["b"])
    XCTAssertTrue(rig.fake("b").wantsToPlay)
    XCTAssertTrue(rig.fake("b").waitsToMinimizeStalling)
    XCTAssertFalse(rig.together.readout.isVisible)
  }

  func testAVideoThatEndedStaysOutOfTheComparisonsAndLiftoffBringsItBack() async throws {
    let short = Flight(id: "s", leadIn: 2000, hoursAgo: 4, duration: 2100)
    let rig = try await started([Flights.a, short])
    await rig.turnOn()
    await rig.play(200)
    XCTAssertEqual(rig.tile("s").phase, .ended)
    await rig.stall("a")
    XCTAssertEqual(rig.startsCount("a"), 2)
    XCTAssertEqual(rig.startsCount("s"), 1)
    await rig.perform(.liftoff)
    XCTAssertNotEqual(rig.tile("s").phase, .ended)
    XCTAssertEqual(rig.startsCount("s"), 2)
    XCTAssertEqual(rig.lastStart("s")?.seconds, 1970)
    XCTAssertEqual(rig.lastStart("a")?.seconds, 2786)
  }
}

extension TogetherRig {
  /// Adds `flight` through the row, the way a viewer would: the controls are open and its launch file has been read.
  func add(_ flight: Flight, ready: Bool = true) async throws {
    if ready { offer(flight) }
    if !model.controls.isOpen { model.openControls(.first) }
    await settle()
    await rig.tick(1)
    let listed = model.controls.row.contains { $0.id == flight.id }
    XCTAssertTrue(listed, "\(flight.id) was not in the row")
    model.add(flight.video)
    await settle()
  }
}
