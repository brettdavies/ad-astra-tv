import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import AVFoundation
import XCTest

@MainActor
final class PlayGroupTests: XCTestCase {
  private let group = PlayGroup()
  private var commands: [String] = []
  private let origin = Date(timeIntervalSince1970: 1_700_000_000)

  private func players(_ names: [String]) throws -> [FakePlayer] {
    let url = try XCTUnwrap(URL(string: "https://video.example/list.m3u8"))
    return names.map { name in
      let player = FakePlayer()
      player.dateOrigin = origin
      player.duration = 600
      player.load(url, isLive: false, fixedPoint: FixedPoint(date: origin.addingTimeInterval(100), clock: 0))
      player.log = { [weak self] in self?.commands.append("\($0) \(name)") }
      return player
    }
  }

  func testAllJoinBeforeOneIsMovedAndOnlyOnePlays() async throws {
    let four = try players(["a", "b", "c", "d"])
    for player in four { group.add(player) }
    group.seek(to: -30)
    await settle()
    group.play()

    XCTAssertEqual(commands, ["join a", "join b", "join c", "join d", "seek a", "play a"])
    XCTAssertEqual(four.map(\.position), [70, 70, 70, 70])
    XCTAssertTrue(four.allSatisfy(\.wantsToPlay))
  }

  /// A player reports the place it was sent to before it has moved there.
  func testAMoveIsWaitedForUntilAnsweredButNotForEver() async throws {
    let two = try players(["a", "b"])
    for player in two {
      player.position = 70
      group.add(player)
    }
    two[0].holdsSeeks = true
    group.seek(to: -30)
    let time = ManualTime()
    var arrived = false
    Task {
      await group.arrive(at: -30, time: time)
      arrived = true
    }
    await step(time, by: 5)
    XCTAssertFalse(arrived, "it did not wait long enough for the answer")
    for _ in 0 ..< 40 where !arrived {
      await step(time, by: 0.1)
      await settle()
    }
    XCTAssertTrue(arrived, "a move that is never answered was waited for")
    two[0].releaseHeldSeeks()
  }

  /// Moves the clock only once the wait sleeps on it, so that a busy machine can't make it miss a step.
  private func step(_ time: ManualTime, by seconds: Double) async {
    _ = await waitUntil { time.pendingSleepers > 0 }
    await time.advance(by: seconds)
  }

  private func arrival(at clock: Double, time: ManualTime) -> Once {
    let arrived = Once()
    Task {
      await group.arrive(at: clock, time: time)
      arrived.fired = true
    }
    return arrived
  }

  /// Back from the Home screen the system moves only the member that was asked when the others stand close.
  func testAPausedMemberAsCloseAsTheSystemLeavesItIsNotWaitedFor() async throws {
    let two = try players(["a", "b"])
    for player in two { group.add(player) }
    group.seek(to: -30)
    await settle()
    two[1].position = 70.8
    let time = ManualTime()
    let arrived = arrival(at: -30, time: time)
    await step(time, by: 0.5)
    _ = await waitUntil { time.pendingSleepers > 0 }
    XCTAssertFalse(arrived.fired, "one far off was not waited for")
    two[1].position = 70.08
    await step(time, by: 0.1)
    let done = await waitUntil { arrived.fired }
    XCTAssertTrue(done, "one that play lines up was waited for")
  }

  func testAGroupThatPlaysHasArrivedOnceAllAreTogetherPastThePlace() async throws {
    let two = try players(["a", "b"])
    for player in two { group.add(player) }
    group.seek(to: -30)
    await settle()
    two[0].position = 70.5
    two[1].position = 200
    let time = ManualTime()
    let arrived = arrival(at: -30, time: time)
    await step(time, by: 1)
    XCTAssertFalse(arrived.fired, "one had not moved yet")
    two[1].position = 70.5
    await step(time, by: 0.1)
    let done = await waitUntil { arrived.fired }
    XCTAssertTrue(done, "a group that moved on was waited for")
  }

  func testAVideoThatStartsAfterThePlaceCountsFromItsFirstSecond() async throws {
    let two = try players(["a", "b"])
    let url = try XCTUnwrap(two[1].loaded?.url)
    two[1].load(url, isLive: false, fixedPoint: FixedPoint(date: origin.addingTimeInterval(20), clock: 0))
    for player in two { group.add(player) }
    group.seek(to: -30)
    await settle()
    two[0].position = 70
    two[1].position = 0
    let time = ManualTime()
    let arrived = arrival(at: -30, time: time)
    await step(time, by: 0.1)
    let done = await waitUntil { arrived.fired }
    XCTAssertTrue(done, "it was waited for at a place it does not have")
  }

  /// Two members whose move reached only the first: it stands there, the second where `second` says.
  private func half(sentTo clock: Double, second: Double) async throws -> [FakePlayer] {
    let two = try players(["a", "b"])
    for player in two { group.add(player) }
    group.seek(to: clock)
    await settle()
    two[1].position = second
    commands = []
    return two
  }

  func testALostMoveIsSentAgainOnceThroughTheMemberThatIsNotThere() async throws {
    let two = try await half(sentTo: -30, second: 200)
    two[1].seeksSucceed = false
    let time = ManualTime()
    let arrived = arrival(at: -30, time: time)
    await step(time, by: 1.1)
    await settle()
    for _ in 0 ..< 80 where !arrived.fired {
      await step(time, by: 0.1)
      await settle()
    }
    XCTAssertEqual(commands, ["seek b"])
  }

  func testAMoveThatLandsWithinASecondIsNotSentAgain() async throws {
    let two = try await half(sentTo: -30, second: 200)
    let time = ManualTime()
    let arrived = arrival(at: -30, time: time)
    await step(time, by: 0.5)
    two[1].position = 70
    await step(time, by: 0.1)
    let done = await waitUntil { arrived.fired }
    XCTAssertTrue(done)
    XCTAssertEqual(commands, [])
  }

  func testACancelledWaitSendsNothing() async throws {
    _ = try await half(sentTo: -30, second: 200)
    let time = ManualTime()
    let wait = Task { await group.arrive(at: -30, time: time) }
    await step(time, by: 0.5)
    wait.cancel()
    await wait.value
    await time.advance(by: 2)
    await settle()
    XCTAssertEqual(commands, [])
  }

  func testAMoveIsNeverSentAgainThroughAVideoThatStartsAfterThePlace() async throws {
    let two = try players(["a", "b"])
    let url = try XCTUnwrap(two[0].loaded?.url)
    two[0].load(url, isLive: false, fixedPoint: FixedPoint(date: origin.addingTimeInterval(20), clock: 0))
    for player in two { group.add(player) }
    group.seek(to: -30)
    await settle()
    // Neither is where it was sent.
    two[0].position = 50
    two[1].position = 200
    commands = []
    let time = ManualTime()
    let arrived = arrival(at: -30, time: time)
    for _ in 0 ..< 90 where !arrived.fired {
      await step(time, by: 0.1)
      await settle()
    }
    XCTAssertEqual(commands, ["seek b"])
  }

  func testAPressGoesThroughAnotherMemberWhenTheFirstHasNoData() throws {
    let two = try players(["a", "b"])
    for player in two { group.add(player) }
    two[0].isDry = true
    group.pause()
    XCTAssertEqual(commands.last, "pause b")

    // With no data anywhere it still goes through one of them.
    two[1].isDry = true
    group.play()
    XCTAssertEqual(commands.last, "play a")
  }

  func testAPressDoesNotGoThroughAMemberThatIsStillLoading() throws {
    let two = try players(["a", "b"])
    two[0].loadHangs = true
    let url = try XCTUnwrap(two[0].loaded?.url)
    two[0].load(url, isLive: false, fixedPoint: two[0].fixedPoint)
    for player in two { group.add(player) }
    group.pause()
    XCTAssertEqual(commands.last, "pause b")
  }

  func testASteppedOutMemberSendsNothingAndComingBackBringsTheOthersToIt() throws {
    let two = try players(["a", "b"])
    for player in two { group.add(player) }
    group.stepOut(two[0])
    group.play()
    XCTAssertEqual(commands.last, "play b")
    XCTAssertFalse(two[0].wantsToPlay)

    two[0].position = 250
    group.stepBack(two[0])
    XCTAssertEqual(two[1].position, 250)
  }

  func testOnlyAVideoThatWouldBePastItsEndLeavesBeforeAJump() throws {
    let two = try players(["a", "b"])
    two[0].duration = 150
    for player in two { group.add(player) }
    XCTAssertEqual(group.leaving(beforeJumpTo: 40).count, 0)
    XCTAssertEqual(group.leaving(beforeJumpTo: 50).map(ObjectIdentifier.init), [ObjectIdentifier(two[0])])
  }

  /// A player that pauses at its end would pause the whole group.
  func testAMemberDoesNotPauseAtItsEndUntilItLeaves() {
    let player = StreamPlayer(hosts: nil)
    group.add(player)
    XCTAssertEqual(player.avPlayer.actionAtItemEnd, AVPlayer.ActionAtItemEnd.none)
    group.remove(player)
    XCTAssertEqual(player.avPlayer.actionAtItemEnd, .pause)
    player.close()
  }

  /// The single view sends the group nothing, so its end is its own.
  func testAMemberPausesAtItsEndWhileItIsSteppedOut() {
    let player = StreamPlayer(hosts: nil)
    group.add(player)
    group.stepOut(player)
    XCTAssertEqual(player.avPlayer.actionAtItemEnd, .pause)
    group.stepBack(player)
    XCTAssertEqual(player.avPlayer.actionAtItemEnd, AVPlayer.ActionAtItemEnd.none)
    player.close()
  }

  func testAClosedPlayerHasLeft() {
    let player = StreamPlayer(hosts: nil)
    group.add(player)
    XCTAssertEqual(group.medium.connectedPlaybackCoordinators.count, 1)
    player.close()
    XCTAssertEqual(group.medium.connectedPlaybackCoordinators.count, 0)
  }

  func testWaitingForTheOthersIsNotAStop() {
    XCTAssertEqual(StreamPlayer.waitingState(for: .waitingForCoordinatedPlayback), .paused)
    XCTAssertEqual(StreamPlayer.waitingState(for: .toMinimizeStalls), .waiting)
  }
}
