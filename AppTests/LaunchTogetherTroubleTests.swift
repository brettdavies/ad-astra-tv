import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LaunchTogetherTroubleTests: XCTestCase {
  private func started(_ shown: [Flight] = [Flights.a, Flights.b], also: [Flight] = []) async throws -> TogetherRig {
    let rig = try await TogetherRig.make(showing: shown, also: also, test: self)
    await rig.turnOn()
    await rig.play(60)
    return rig
  }

  func testAVideoThatIsNotReadyAfterTenSecondsIsLeftToItsReconnectAndTheOthersStart() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    rig.fake("b").loadHangs = true
    await rig.turnOn()
    await rig.rig.advance(9.9)
    XCTAssertFalse(rig.fake("a").wantsToPlay)
    await rig.rig.advance(0.2)
    XCTAssertTrue(rig.fake("a").wantsToPlay)
    XCTAssertEqual(rig.clock("a"), -30, accuracy: 0.001)
    XCTAssertEqual(rig.tile("b").phase, .reconnecting)
    XCTAssertNil(rig.fake("b").group)
  }

  func testAVideoWhoseReconnectHasStartedLeavesTheGroup() async throws {
    let rig = try await started()
    rig.fake("b").state = .waiting
    await rig.rig.tick(9)
    XCTAssertNotNil(rig.fake("b").group, "a stalled video left before its reconnect")
    await rig.rig.tick(3)
    XCTAssertEqual(rig.tile("b").phase, .reconnecting)
    XCTAssertNil(rig.fake("b").group)
    XCTAssertTrue(rig.fake("a").wantsToPlay)
  }

  func testAVideoWhoseOldPlayerGetsGoingAgainComesBackToTheGroup() async throws {
    let rig = try await started()
    rig.fake("b").state = .waiting
    await rig.rig.tick(12)
    XCTAssertNil(rig.fake("b").group)
    rig.fake("b").state = .playing
    rig.fake("b").send(.state(.playing))
    await settle()
    await rig.rig.tick(1)
    XCTAssertNotNil(rig.fake("b").group)
  }

  func testAReplacedPlayerJoinsAtTheOthersClockAndIsNotMovedByTheApp() async throws {
    let rig = try await started()
    let moves = rig.moves("a")
    rig.fake("b").send(.failed("the video failed"))
    let candidate = try await rig.comeBack(Flights.b)
    XCTAssertEqual(candidate.loaded?.url, rig.tile("b").video.streamURL)
    XCTAssertEqual(rig.clock("b"), rig.clock("a"), accuracy: 0.001)
    XCTAssertTrue(candidate.wantsToPlay)
    XCTAssertTrue(candidate.seekTargets.isEmpty)
    XCTAssertEqual(rig.moves("a"), moves)
  }

  func testAVideoReplacedDuringTheStartStartsWithTheOthers() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    rig.fake("b").loadHangs = true
    await rig.turnOn()
    rig.fake("a").fail("lost")
    await rig.reach(.reconnecting, of: "a")
    let second = try await rig.comeBack(Flights.a)
    await rig.rig.tick(1)
    rig.fake("b").loadHangs = false
    rig.fake("b").send(.ready)
    await rig.rig.advance(1.1)
    XCTAssertEqual(rig.tile("a").phase, .playing)
    XCTAssertNotNil(second.group)
    XCTAssertEqual(rig.clock("a"), -30, accuracy: 0.001)
  }

  func testLiftoffWhileAReconnectedVideoStillLoadsTakesItAlong() async throws {
    let rig = try await started()
    rig.fake("b").send(.failed("the video failed"))
    let candidate = await rig.rig.candidate(3)
    candidate.send(.ready)
    let swapped = await waitUntil { rig.tile("b").player === candidate }
    XCTAssertTrue(swapped)
    await settle()
    await rig.perform(.liftoff)
    candidate.dateOrigin = Flights.b.origin
    candidate.duration = Double(Flights.b.duration)
    candidate.send(.ready)
    await settle()
    XCTAssertEqual(rig.clock("b"), -30, accuracy: 0.001)
    XCTAssertEqual(rig.tile("b").phase, .playing)
  }

  func testTheFirstVideoBackIntoAnEmptyGroupTakesTheLastClockItSaw() async throws {
    let rig = try await started()
    let seen = rig.clock("a")
    for id in ["a", "b"] { rig.fake(id).send(.failed("the video failed")) }
    await settle()
    await rig.rig.tick(1)
    XCTAssertTrue(rig.together.group.members.isEmpty)
    let first = await rig.rig.candidate(3)
    let second = await rig.rig.candidate(4)
    let candidate = try XCTUnwrap([first, second].first { $0.loaded?.url == rig.fake("a").loaded?.url })
    candidate.dateOrigin = Flights.a.origin
    candidate.duration = Double(Flights.a.duration)
    candidate.send(.ready)
    await settle()
    XCTAssertEqual(rig.clock("a"), seen, accuracy: 1)
    XCTAssertTrue(candidate.wantsToPlay)
  }

  func testTryAgainWhileItIsOnBringsBackAVideoThatCannotPlayInStepWithTheOthers() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b, Flights.c], failing: ["c"], test: self)
    await rig.turnOn()
    await rig.play(10)
    XCTAssertEqual(rig.tile("c").phase, .cannotPlay)
    XCTAssertFalse(rig.model.pressed("c"))
    XCTAssertEqual(rig.model.focusRequest?.target, .button(.tryAgain))
    rig.model.performLater(.tryAgain)
    try await rig.comeBack(Flights.c, candidate: 4)
    XCTAssertEqual(rig.clock("c"), rig.clock("a"), accuracy: 0.001)
  }

  func testAVideoThatEndedLeavesTheGroupAndLiftoffBringsItBack() async throws {
    let short = Flight(id: "s", leadIn: 2000, hoursAgo: 4, duration: 2100)
    let rig = try await started([Flights.a, short])
    await rig.play(140)
    XCTAssertEqual(rig.tile("s").phase, .ended)
    XCTAssertNil(rig.fake("s").group)
    await rig.perform(.liftoff)
    XCTAssertNotEqual(rig.tile("s").phase, .ended)
    XCTAssertEqual(rig.clock("s"), -30, accuracy: 0.001)
    XCTAssertEqual(rig.clock("a"), -30, accuracy: 0.001)
    XCTAssertTrue(rig.fake("s").wantsToPlay)
  }

  func testDroppingBelowTwoPicturesTurnsItOffAndLeavesTheLastOnePlaying() async throws {
    let rig = try await started()
    await rig.perform(.remove)
    XCTAssertFalse(rig.together.isOn)
    XCTAssertEqual(rig.model.tiles.map(\.id), ["b"])
    XCTAssertTrue(rig.fake("b").wantsToPlay)
    XCTAssertFalse(rig.together.readout.isVisible)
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
