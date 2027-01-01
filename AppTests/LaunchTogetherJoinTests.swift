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

  func testAnAddedVideoStartsAtTheClockTheOthersHaveReachedAndMovesNone() async throws {
    let rig = try await started()
    let moves = rig.movesByTheApp
    try await rig.add(Flights.e)
    XCTAssertEqual(rig.clock("e"), rig.clock("a"), accuracy: 0.001)
    XCTAssertTrue(rig.fake("e").wantsToPlay)
    XCTAssertEqual(rig.movesByTheApp, moves)
  }

  func testAVideoAddedAfterNextMomentIsDatedFromThatEvent() async throws {
    let rig = try await started()
    await rig.perform(.nextMoment)
    try await rig.add(Flights.e)
    XCTAssertEqual(rig.fake("e").fixedPoint, FixedPoint(date: Flights.e.liftoff.addingTimeInterval(58), clock: 58))
    XCTAssertEqual(rig.clock("e"), rig.clock("a"), accuracy: 0.001)
  }

  func testAVideoThatJoinsWhileTheStartIsBeingPreparedIsPreparedWithIt() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], also: [Flights.e], test: self)
    rig.fake("b").loadHangs = true
    await rig.turnOn()
    try await rig.add(Flights.e)
    XCTAssertFalse(rig.fake("e").wantsToPlay)
    await rig.rig.advance(10)
    XCTAssertEqual(rig.clock("e"), -30, accuracy: 0.001)
    XCTAssertTrue(rig.fake("e").wantsToPlay)
  }

  func testAVideoLoadingOutsideAStartJoinsOnlyOnceLoaded() async throws {
    let rig = try await started()
    try await rig.add(Flights.e, ready: false)
    XCTAssertNil(rig.fake("e").group, "the others would wait for it")
    let fake = rig.fake("e")
    fake.dateOrigin = Flights.e.origin
    fake.duration = Double(Flights.e.duration)
    fake.send(.ready)
    let joined = await waitUntil { fake.group != nil }
    XCTAssertTrue(joined, "it never joined")
  }

  func testAFirstFrameBeforeAVideoIsPlacedLeavesItsStill() async throws {
    let rig = try await started()
    try await rig.add(Flights.e, ready: false)
    let fake = rig.fake("e")
    fake.send(.firstFrame)
    await settle()
    XCTAssertTrue(rig.tile("e").isHoldingStill, "the still lifted before the video was placed")
    fake.dateOrigin = Flights.e.origin
    fake.duration = Double(Flights.e.duration)
    fake.send(.ready)
    let lifted = await waitUntil { !rig.tile("e").isHoldingStill }
    XCTAssertTrue(lifted, "the still stayed")
  }

  func testAVideoRevivedByAJumpIsJudgedByWhereTheJumpGoes() async throws {
    let short = Flight(id: "s", leadIn: 40, hoursAgo: 4, duration: 100)
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b, short], test: self)
    await rig.turnOn()
    await rig.play(130)
    XCTAssertEqual(rig.tile("s").phase, .ended)
    rig.fake("a").holdsSeeks = true
    await rig.perform(.liftoff)
    let settled = await waitUntil { !rig.together.joining.contains("s") }
    XCTAssertTrue(settled)
    XCTAssertNotEqual(rig.tile("s").phase, .ended, "it was judged by the place the others are leaving")
    rig.fake("a").releaseHeldSeeks()
  }

  func testAVideoArrivingUnderAMoveKeepsItsStillUntilTheMoveEnds() async throws {
    let rig = try await started()
    rig.fake("a").holdsSeeks = true
    await rig.perform(.liftoff)
    try await rig.add(Flights.e, ready: false)
    let fake = rig.fake("e")
    fake.dateOrigin = Flights.e.origin
    fake.duration = Double(Flights.e.duration)
    fake.send(.ready)
    let joined = await waitUntil { fake.group != nil }
    XCTAssertTrue(joined)
    XCTAssertTrue(rig.tile("e").isHoldingStill, "shown before it was placed")
    fake.holdsSeeks = false
    rig.fake("a").releaseHeldSeeks()
    await rig.rig.advance(8.1)
    XCTAssertFalse(rig.tile("e").isHoldingStill, "the still stayed")
  }

  func testAVideoBeingLinedUpIsNotOverForStandingAtItsEnd() async throws {
    let rig = try await started()
    try await rig.add(Flights.e, ready: false)
    rig.fake("e").send(.ended)
    await settle()
    XCTAssertNotEqual(rig.tile("e").phase, .ended)
  }

  func testAnEndThatCameWhileAVideoWasLinedUpIsNotLost() async throws {
    let rig = try await started()
    rig.fake("a").holdsSeeks = true
    await rig.perform(.liftoff)
    try await rig.add(Flights.e, ready: false)
    let fake = rig.fake("e")
    fake.dateOrigin = Flights.e.origin
    fake.duration = Double(Flights.e.duration)
    fake.send(.ready)
    let joined = await waitUntil { fake.group != nil }
    XCTAssertTrue(joined)
    rig.fake("a").releaseHeldSeeks()
    await settle()
    // No move shifts it from its end, so the wait runs out without it.
    fake.seeksSucceed = false
    fake.position = Double(Flights.e.duration)
    fake.send(.ended)
    await rig.rig.advance(8.1)
    XCTAssertEqual(rig.tile("e").phase, .ended)
  }

  func testAVideoThatWouldStartAfterItsEndEndsInsteadOfStarting() async throws {
    let short = Flight(id: "s", leadIn: 40, hoursAgo: 4, duration: 60)
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], also: [short], test: self)
    await rig.turnOn()
    await rig.play(130)
    try await rig.add(short)
    let ended = await waitUntil { rig.tile("s").phase == .ended }
    XCTAssertTrue(ended, "the video that starts after its end did not end")
    XCTAssertNil(rig.fake("s").group)
  }

  func testReplacingThePictureWithTheSoundAtFourKeepsTheStepOfTheOthers() async throws {
    let rig = try await TogetherRig.make(
      showing: [Flights.a, Flights.b, Flights.c, Flights.d], also: [Flights.e], test: self
    )
    await rig.turnOn()
    await rig.play(100)
    let moves = ["b", "c", "d"].map(rig.moves)
    rig.model.openControls(.first)
    await rig.rig.advance(1)
    await rig.perform(.remove)
    let sound = try XCTUnwrap(rig.model.soundID)
    XCTAssertNotEqual(sound, "a")
    try await rig.add(Flights.e)
    XCTAssertEqual(rig.model.tiles.count, 4)
    XCTAssertTrue(rig.together.isOn)
    XCTAssertEqual(["b", "c", "d"].map(rig.moves), moves)
    XCTAssertEqual(rig.clock("e"), rig.clock(sound), accuracy: 0.001)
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
    XCTAssertFalse(rig.tile("e").showsPicture, "a picture that was not ready was shown")
    let fake = rig.fake("e")
    fake.dateOrigin = Flights.e.origin
    fake.duration = Double(Flights.e.duration)
    fake.send(.ready)
    let joined = await waitUntil { fake.wantsToPlay }
    XCTAssertTrue(joined, "the picture never joined")
    XCTAssertEqual(rig.clock("e"), rig.clock("a"), accuracy: 0.001)
  }

  func testPressingPlayWhileAVideoIsStillJoiningDoesNotStartIt() async throws {
    let rig = try await started()
    try await rig.add(Flights.e, ready: false)
    rig.model.togglePlayPause()
    rig.model.togglePlayPause()
    await settle()
    XCTAssertFalse(rig.tile("e").showsPicture)
    XCTAssertTrue(rig.fake("a").wantsToPlay)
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

  /// Three recordings at their own places, one of them paused, with the mode off.
  private func apart() async throws -> TogetherRig {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b, Flights.c], also: [Flights.d], test: self)
    for (id, clock) in [("a", 19.0), ("b", 12), ("c", 8)] { rig.set(id, clock: clock) }
    rig.fake("b").pause()
    return rig
  }

  private func assertLeftAlone(_ rig: TogetherRig, _ ids: [String], loads: [Int], file: StaticString = #filePath, line: UInt = #line) async {
    await settle()
    await rig.rig.tick(2)
    XCTAssertEqual(ids.map(rig.clock), ids.map { ["a": 19.0, "b": 12, "c": 8][$0] ?? 0 }, "places", file: file, line: line)
    XCTAssertEqual(ids.map { rig.fake($0).wantsToPlay }, ids.map { $0 != "b" }, "play state", file: file, line: line)
    XCTAssertEqual(ids.map { rig.fake($0).loadCount }, loads, "loads", file: file, line: line)
    XCTAssertFalse(rig.together.readout.isVisible, "a clock for a mode that is off", file: file, line: line)
  }

  func testWithTheModeOffRemovingAVideoLeavesTheOthersAlone() async throws {
    let rig = try await apart()
    let loads = ["a", "c"].map { rig.fake($0).loadCount }
    rig.model.session.remove("b")
    rig.model.changed()
    XCTAssertEqual(rig.model.tiles.map(\.id), ["a", "c"])
    await assertLeftAlone(rig, ["a", "c"], loads: loads)
  }

  func testWithTheModeOffReplacingAVideoLeavesTheOthersAlone() async throws {
    let rig = try await apart()
    let loads = ["a", "b"].map { rig.fake($0).loadCount }
    rig.offer(Flights.d)
    rig.model.replace("c", with: Flights.d.video)
    XCTAssertEqual(rig.model.tiles.map(\.id), ["a", "d", "b"])
    await assertLeftAlone(rig, ["a", "b"], loads: loads)
  }
}
