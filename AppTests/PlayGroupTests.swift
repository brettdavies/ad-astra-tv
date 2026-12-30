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
    await settle()
    await time.advance(by: 5)
    XCTAssertFalse(arrived, "it did not wait long enough for the answer")
    for _ in 0 ..< 40 where !arrived {
      await time.advance(by: 0.1)
    }
    XCTAssertTrue(arrived, "a move that is never answered was waited for")
    two[0].releaseHeldSeeks()
  }

  func testAPressGoesThroughAnotherMemberWhenTheFirstHasNoData() throws {
    let two = try players(["a", "b"])
    for player in two { group.add(player) }
    two[0].isDry = true
    group.pause()
    XCTAssertEqual(commands.last, "pause b")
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
