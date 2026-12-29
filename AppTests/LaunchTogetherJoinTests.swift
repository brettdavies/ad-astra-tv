import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LaunchTogetherJoinTests: XCTestCase {
  private func started(also extra: [Flight] = [Flights.e]) async throws -> TogetherRig {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], also: extra, test: self)
    await rig.turnOn()
    await rig.play(60)
    return rig
  }

  func testAVideoThatJoinsDuringAStallHoldTakesTheClockOfTheOthersAndDoesNotRestartThem() async throws {
    let rig = try await started()
    let jumps = rig.fake("a").dateTargets.count
    let place = rig.fake("a").position
    rig.fake("b").prerollHangs = true
    await rig.stall("b")
    try await rig.add(Flights.e)
    await rig.rig.advance(10)
    XCTAssertEqual(rig.fake("a").dateTargets.count, jumps, "the others were moved back to the start")
    XCTAssertEqual(rig.startsCount("a"), 2)
    XCTAssertEqual(rig.lastStart("a")?.seconds ?? 0, place, accuracy: 1e-6)
    XCTAssertEqual(rig.tile("b").phase, .reconnecting)
    XCTAssertEqual(rig.startsCount("e"), 1)
    XCTAssertEqual(rig.clock("e"), rig.clock("a"), accuracy: 1e-6)
    XCTAssertEqual(rig.lastStart("e")?.hostTime, rig.lastStart("a")?.hostTime)
  }

  func testAVideoThatJoinsWhileTheStartIsBeingPreparedIsPreparedWithIt() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], also: [Flights.e], test: self)
    rig.fake("b").prerollHangs = true
    await rig.turnOn()
    let jumps = rig.fake("a").dateTargets.count
    try await rig.add(Flights.e)
    await rig.rig.advance(10)
    XCTAssertEqual(rig.fake("a").dateTargets.count, jumps, "the start was begun again")
    XCTAssertEqual(rig.startsCount("a"), 1)
    XCTAssertEqual(rig.startsCount("e"), 1)
    XCTAssertEqual(rig.lastStart("e")?.seconds, rig.place("e", atClock: -30))
    XCTAssertEqual(rig.lastStart("e")?.hostTime, rig.lastStart("a")?.hostTime)
  }

  func testAVideoThatJoinsWithNoPictureToFollowTakesTheLastClockItSawNotTheStart() async throws {
    let ends = Flight(id: "a", leadIn: 2816, hoursAgo: 24, duration: 3011)
    let rig = try await TogetherRig.make(showing: [ends, Flights.b], test: self)
    rig.fake("b").seeksSucceed = false
    await rig.turnOn()
    await rig.reach(.reconnecting, of: "b")
    XCTAssertEqual(rig.tile("b").phase, .reconnecting)
    rig.set("a", clock: 190)
    await rig.play(2)
    await rig.play(5)
    XCTAssertEqual(rig.tile("a").phase, .ended)
    let candidate = await rig.rig.candidate(3)
    candidate.dateOrigin = Flights.b.origin
    candidate.duration = Double(Flights.b.duration)
    candidate.send(.ready)
    let swapped = await waitUntil { rig.tile("b").player === candidate }
    XCTAssertTrue(swapped, "the new player was never used")
    await settle()
    XCTAssertEqual(candidate.starts.count, 1)
    XCTAssertGreaterThan(rig.clock("b"), 150, "it went back to the start")
    XCTAssertEqual(rig.clock("b"), 194, accuracy: 0.5, "time was added for a stretch in which nothing played")
  }

  func testWhenEveryPictureFailsTheFirstStartTheFirstOneBackStartsAtTheStartClock() async throws {
    let rig = try await bothHandedOver()
    let candidate = try await comeBack(rig, Flights.a, candidates: 3 ... 4)
    XCTAssertEqual(candidate.starts.count, 1, "nothing started the picture that came back")
    XCTAssertEqual(candidate.starts.last?.seconds, rig.place("a", atClock: -28))
  }

  func testTwoPicturesReplacedDuringTheStartComeBackInStep() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    for id in ["a", "b"] { rig.fake(id).prerollFailures = 2 }
    await rig.turnOn()
    let first = try await comeBack(rig, Flights.a, candidates: 3 ... 4, host: 1000)
    let second = try await comeBack(rig, Flights.b, candidates: 3 ... 4, host: 1000)
    XCTAssertEqual(try line(second, Flights.b), try line(first, Flights.a), accuracy: 1e-6)
  }

  func testAPictureThatFollowsOneStillWaitingToMoveIsInStepWithAllThree() async throws {
    let flights = [Flights.a, Flights.b, Flights.c]
    let rig = try await TogetherRig.make(showing: flights, test: self)
    rig.model.moved(to: "b")
    for flight in flights { rig.fake(flight.id).prerollFailures = 2 }
    await rig.turnOn()
    var lines: [Double] = []
    for (flight, host) in zip(flights, [1000, 1000.4, 1000.8]) {
      for tile in rig.model.tiles { rig.setHost(tile.id, host) }
      let candidate = try await comeBack(rig, flight, candidates: 4 ... 6, host: host)
      try lines.append(line(candidate, flight))
      // A real player stands where it was moved to until its start is due.
      candidate.position = try XCTUnwrap(candidate.seekTargets.last)
    }
    XCTAssertEqual(rig.model.soundID, "b")
    for other in lines { XCTAssertEqual(other, lines[0], accuracy: 1e-6) }
    XCTAssertEqual(rig.fake("c").position - (rig.lastStart("c")?.seconds ?? 0), 1, accuracy: 1e-6, "c moved back too far")
  }

  func testPressingPlayWhenNoPictureIsSteadyStillLetsTheNextOneBackStart() async throws {
    let rig = try await bothHandedOver()
    rig.model.togglePlayPause()
    rig.model.togglePlayPause()
    let candidate = try await comeBack(rig, Flights.a, candidates: 3 ... 4)
    XCTAssertEqual(candidate.starts.count, 1, "the Play press was lost")
  }

  func testPicturesHandedOverAtTheDeadlineAreStartedByTheirNewPlayersNotByALateFirstFrame() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    let old = [rig.fake("a"), rig.fake("b")]
    for fake in old { fake.prerollHangs = true }
    await rig.turnOn()
    await rig.rig.advance(10.1)
    await rig.reach(.reconnecting, of: "a")
    await rig.reach(.reconnecting, of: "b")
    for fake in old { fake.send(.firstFrame) }
    await rig.rig.tick(8)
    XCTAssertEqual(rig.tile("a").phase, .reconnecting)
    XCTAssertEqual(rig.tile("b").phase, .reconnecting)
    let candidate = try await comeBack(rig, Flights.a, candidates: 3 ... 4)
    XCTAssertEqual(candidate.starts.count, 1, "nothing started the picture that came back")
    XCTAssertEqual(candidate.starts.last?.seconds, rig.place("a", atClock: -28))
  }

  func testAPictureThatJoinsWithTheSoundIsPlacedByTheOthersAndDoesNotLeadThem() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    rig.model.moved(to: "b")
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
    XCTAssertEqual(rig.clock("b"), rig.clock("a") + 1, accuracy: 1e-6, "it was placed by its own clock")
    XCTAssertEqual(rig.startsCount("a"), 1)
  }

  func testAHeldPictureThatGetsANewPlayerReleasesTheHoldAtOnce() async throws {
    let rig = try await started(also: [])
    rig.fake("b").prerollHangs = true
    await rig.stall("b")
    XCTAssertEqual(rig.together.holding, "b")
    rig.fake("b").prerollHangs = false
    rig.together.joined(rig.tile("b"))
    await settle()
    XCTAssertNil(rig.together.holding)
    XCTAssertEqual(rig.startsCount("a"), 2, "the others waited for the end of the hold")
    XCTAssertEqual(rig.startsCount("b"), 2)
    XCTAssertEqual(rig.clock("b"), rig.clock("a"), accuracy: 1.1)
  }

  func testAJoinThatTheBackgroundDroppedStartsAgainWhenTheAppComesBack() async throws {
    let rig = try await started()
    try await rig.add(Flights.e, ready: false)
    XCTAssertTrue(rig.together.joining.contains("e"))
    rig.model.scenePhaseChanged(.background)
    XCTAssertTrue(rig.together.joining.isEmpty)
    rig.model.resume()
    await settle()
    XCTAssertTrue(rig.together.joining.contains("e"))
    XCTAssertEqual(rig.startsCount("e"), 0, "a picture that was not ready was started")
    XCTAssertEqual(rig.startsCount("a"), 2)
    let fake = rig.fake("e")
    fake.dateOrigin = Flights.e.origin
    fake.duration = Double(Flights.e.duration)
    fake.send(.ready)
    let joined = await waitUntil { rig.startsCount("e") == 1 }
    XCTAssertTrue(joined, "the picture never joined")
    XCTAssertEqual(rig.lastStart("e")?.hostTime, rig.lastStart("a")?.hostTime)
    XCTAssertEqual(rig.clock("e"), rig.clock("a"), accuracy: 1e-6)
  }

  func testLiftoffWhileAReconnectedPictureIsStillJoiningTakesItAlong() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    rig.fake("b").seeksSucceed = false
    await rig.turnOn()
    await rig.play(10)
    let candidate = await rig.rig.candidate(3)
    candidate.send(.ready)
    let swapped = await waitUntil { rig.tile("b").player === candidate }
    XCTAssertTrue(swapped, "the new player was never used")
    await settle()
    XCTAssertTrue(rig.together.joining.contains("b"))
    await rig.perform(.liftoff)
    candidate.dateOrigin = Flights.b.origin
    candidate.duration = Double(Flights.b.duration)
    candidate.send(.ready)
    let started = await waitUntil { candidate.starts.count == 1 }
    XCTAssertTrue(started, "the picture that was joining was left out of the start")
    XCTAssertEqual(candidate.starts.last?.seconds, rig.place("b", atClock: -30))
    XCTAssertEqual(candidate.starts.last?.hostTime, rig.lastStart("a")?.hostTime)
    XCTAssertEqual(rig.tile("b").phase, .playing)
  }

  private func bothHandedOver() async throws -> TogetherRig {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    rig.fake("a").seeksSucceed = false
    rig.fake("b").seeksSucceed = false
    await rig.turnOn()
    await rig.reach(.reconnecting, of: "a")
    await rig.reach(.reconnecting, of: "b")
    XCTAssertEqual(rig.tile("a").phase, .reconnecting)
    XCTAssertEqual(rig.tile("b").phase, .reconnecting)
    return rig
  }

  /// The launch clock less the host time at the last start; equal for pictures that run in step.
  private func line(_ player: FakePlayer, _ flight: Flight) throws -> Double {
    try XCTUnwrap(player.starts.last.map { $0.seconds - flight.leadIn - $0.hostTime })
  }

  private func comeBack(
    _ rig: TogetherRig, _ flight: Flight, candidates numbers: ClosedRange<Int>, host: Double = 0
  ) async throws -> FakePlayer {
    var found: [FakePlayer] = []
    for number in numbers { await found.append(rig.rig.candidate(number)) }
    let old = rig.fake(flight.id).loaded?.url
    let candidate = try XCTUnwrap(found.first { $0.loaded?.url == old })
    candidate.hostTime = host
    candidate.dateOrigin = flight.origin
    candidate.duration = Double(flight.duration)
    candidate.send(.ready)
    let swapped = await waitUntil { rig.tile(flight.id).player === candidate }
    XCTAssertTrue(swapped, "the new player was never used")
    await settle()
    return candidate
  }

  func testAVideoThatWouldStartAfterItsEndEndsInsteadOfStarting() async throws {
    let short = Flight(id: "s", leadIn: 40, hoursAgo: 4, duration: 60)
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], also: [short], test: self)
    await rig.turnOn()
    await rig.play(130)
    try await rig.add(short)
    let ended = await waitUntil { rig.tile("s").phase == .ended }
    XCTAssertTrue(ended, "the video that starts after its end did not end")
    XCTAssertEqual(rig.startsCount("s"), 0)
    XCTAssertEqual(rig.startsCount("a"), 1)
  }

  func testPressingPlayWhileAVideoIsStillJoiningDoesNotStartIt() async throws {
    let rig = try await started()
    try await rig.add(Flights.e, ready: false)
    XCTAssertTrue(rig.together.joining.contains("e"))
    rig.model.togglePlayPause()
    rig.model.togglePlayPause()
    await settle()
    XCTAssertEqual(rig.startsCount("e"), 0)
    XCTAssertEqual(rig.startsCount("a"), 2)
    let fake = rig.fake("e")
    fake.dateOrigin = Flights.e.origin
    fake.duration = Double(Flights.e.duration)
    fake.send(.ready)
    let joined = await waitUntil { !rig.together.joining.contains("e") }
    XCTAssertTrue(joined, "the video never finished joining")
    XCTAssertEqual(rig.startsCount("e"), 1)
  }

  func testJoiningAgainWithinTenSecondsIsNotEndedByTheFirstDeadline() async throws {
    let rig = try await started()
    try await rig.add(Flights.e, ready: false)
    await rig.rig.advance(6)
    rig.together.joined(rig.tile("e"))
    await rig.rig.advance(6)
    XCTAssertNotEqual(rig.tile("e").phase, .reconnecting)
    XCTAssertTrue(rig.together.joining.contains("e"))
    await rig.rig.advance(5)
    XCTAssertEqual(rig.tile("e").phase, .reconnecting)
  }
}
