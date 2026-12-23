@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class ReelPlayerEndingTests: XCTestCase {
  func testStopEndsTheReelAndLeavesTheVideoWhereItIsPlaying() async {
    let rig = ReelRig()
    await rig.begin()
    await rig.play(10)
    let place = rig.player.position
    rig.reel.stop()
    XCTAssertEqual(rig.endings, [.stopped])
    XCTAssertEqual(rig.player.position, place)
    XCTAssertEqual(rig.player.state, .playing)
    XCTAssertFalse(rig.reel.isRunning)
    await rig.play(100)
    XCTAssertEqual(rig.started, [0], "the reel went on after Stop")
  }

  func testAScrubEndsTheReel() async {
    let rig = ReelRig()
    await rig.begin()
    rig.reel.scrub()
    XCTAssertEqual(rig.endings, [.scrubbed])
    XCTAssertEqual(rig.player.dateTargets.count, 1)
  }

  func testStoppingDuringTheFadeClearsTheCoverAndNeverJumps() async {
    let rig = ReelRig()
    rig.reel.start()
    _ = await waitUntil { rig.time.pendingSleepers == 1 }
    rig.reel.stop()
    XCTAssertEqual(rig.covers, [true, false])
    XCTAssertTrue(rig.holds.isEmpty)
    await rig.time.advance(by: 1)
    await settle()
    XCTAssertTrue(rig.player.dateTargets.isEmpty)
    XCTAssertEqual(rig.endings, [.stopped])
  }

  func testStoppingWhileTheFadeBackInRunsClearsTheCover() async {
    let rig = ReelRig()
    rig.reel.start()
    _ = await waitUntil { rig.time.pendingSleepers == 1 }
    await rig.time.advance(by: 0.31)
    _ = await waitUntil { rig.covers == [true, false] }
    rig.reel.stop()
    XCTAssertEqual(rig.holds, [true, false])
    XCTAssertEqual(rig.covers, [true, false])
    XCTAssertEqual(rig.endings, [.stopped])
  }

  func testAnotherPartMovingTheVideoForwardPastTheEndEndsTheReelInsteadOfAdvancingIt() async {
    let rig = ReelRig()
    await rig.begin()
    await rig.play(5)
    _ = await rig.player.seek(to: ReelRig.liftoffPosition + 300, tolerance: 0)
    rig.player.advance(by: 1)
    rig.reel.tick()
    await rig.finish()
    XCTAssertEqual(rig.endings, [.movedAway])
    XCTAssertEqual(rig.started, [0], "the reel moved the viewer on from where they went")
    XCTAssertEqual(rig.player.dateTargets.count, 1)
    XCTAssertEqual(rig.player.position, ReelRig.liftoffPosition + 301, accuracy: 0.001)
  }

  func testAnotherPartMovingTheVideoBackEndsTheReel() async {
    let rig = ReelRig()
    await rig.begin()
    await rig.play(20)
    _ = await rig.player.seek(to: ReelRig.liftoffPosition - 10, tolerance: 0)
    rig.reel.tick()
    XCTAssertEqual(rig.endings, [.movedAway])
  }

  func testAPauseAndAStallAreNotAMove() async {
    let rig = ReelRig()
    await rig.begin()
    rig.player.pause()
    for _ in 0 ..< 30 { rig.reel.tick() }
    rig.player.play()
    rig.player.advance(by: 2.5)
    rig.reel.tick()
    XCTAssertTrue(rig.endings.isEmpty)
    XCTAssertTrue(rig.reel.isRunning)
  }

  func testTheReelsOwnJumpIsNotAMove() async {
    let rig = ReelRig()
    await rig.begin()
    rig.reel.skip(forward: true)
    await rig.finish()
    rig.player.advance(by: 1)
    rig.reel.tick()
    XCTAssertTrue(rig.endings.isEmpty)
    XCTAssertEqual(rig.reel.index, 1)
  }

  func testWhenEveryPartFailsTheReelEndsAndStaysInTheVideo() async {
    let rig = ReelRig()
    rig.fail(parts: [0, 1, 2])
    let place = rig.player.position
    await rig.begin()
    XCTAssertEqual(rig.endings, [.failed])
    XCTAssertEqual(rig.player.position, place)
    XCTAssertTrue(rig.started.isEmpty)
    XCTAssertEqual(rig.covers.last, false)
    XCTAssertEqual(rig.holds, [true, false])
    XCTAssertEqual(rig.player.state, .playing)
  }

  func testAFailedJumpAtTheEndOfAPartMovesOnAndNeverTriesTheSameOneEachSecond() async {
    let rig = ReelRig()
    rig.fail(parts: [1, 2])
    await rig.begin()
    await rig.play(46)
    XCTAssertEqual(rig.endings, [.finished])
    await rig.play(20)
    XCTAssertEqual(rig.flaky?.dateTargets.count, 3, "the reel kept retrying a part that failed")
  }

  func testAPlayerSwappedDuringAPartIsNotAMoveWhenItIsStillInThePart() async {
    let rig = ReelRig()
    await rig.begin()
    await rig.play(10)
    let replacement = ReelRig.makePlayer(live: false)
    replacement.position = ReelRig.liftoffPosition
    rig.swap(to: replacement)
    replacement.pause()
    rig.reel.tick()
    rig.reel.tick()
    XCTAssertTrue(rig.endings.isEmpty, "a player that has not started playing was judged")
    replacement.play()
    await rig.play(3)
    XCTAssertTrue(rig.endings.isEmpty)
    XCTAssertTrue(rig.reel.isRunning)
    await rig.play(40)
    XCTAssertEqual(rig.started, [0, 1], "the reel did not carry on with the new player")
    XCTAssertEqual(replacement.dateTargets, [rig.partDate(1)])
  }

  func testAPlayerSwappedToAnotherPlaceEndsTheReelOnceItPlays() async {
    let rig = ReelRig()
    await rig.begin()
    let replacement = ReelRig.makePlayer(live: false)
    replacement.position = ReelRig.liftoffPosition + 800
    rig.swap(to: replacement)
    rig.reel.tick()
    XCTAssertEqual(rig.endings, [.movedAway])
  }

  func testAJumpThatIsOverWhenThePlayerIsReplacedIsRetriedOnTheNewOne() async {
    let rig = ReelRig()
    let replacement = ReelRig.makePlayer(live: false)
    rig.fail(parts: [])
    rig.flaky?.onDateSeek = { [unowned rig] in rig.swap(to: replacement) }
    rig.reel.start()
    await rig.finish()
    XCTAssertEqual(replacement.dateTargets, [rig.partDate(0)])
    XCTAssertEqual(rig.started, [0])
  }

  func testClosingWhileTheFadeBackInRunsEndsNothingAndClearsTheCover() async {
    let rig = ReelRig()
    rig.reel.start()
    _ = await waitUntil { rig.time.pendingSleepers == 1 }
    await rig.time.advance(by: 0.31)
    _ = await waitUntil { rig.covers == [true, false] }
    rig.reel.close()
    XCTAssertTrue(rig.endings.isEmpty)
    XCTAssertEqual(rig.holds, [true, false])
    XCTAssertEqual(rig.covers, [true, false])
    XCTAssertFalse(rig.reel.isRunning)
    await rig.time.advance(by: 1)
    await settle()
    XCTAssertEqual(rig.player.dateTargets.count, 1)
  }
}
