@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class ReelPlayerTests: XCTestCase {
  func testStartingJumpsToTheFirstPartByDateAndReportsIt() async {
    let rig = ReelRig()
    await rig.begin()
    XCTAssertEqual(rig.player.dateTargets, [rig.partDate(0)])
    XCTAssertEqual(rig.started, [0])
    XCTAssertEqual(rig.reel.index, 0)
    XCTAssertTrue(rig.reel.isRunning)
    XCTAssertEqual(rig.player.position, ReelRig.liftoffPosition - 20, accuracy: 0.001)
  }

  func testStartingAPausedVideoPlaysItForTheShortVersionAndCatchUp() async {
    for live in [false, true] {
      let rig = ReelRig(live: live)
      rig.player.pause()
      rig.reel.start()
      _ = await waitUntil { rig.time.pendingSleepers == 1 }
      XCTAssertFalse(rig.player.wantsToPlay, "it played before the jump, live: \(live)")
      await rig.finish()
      XCTAssertTrue(rig.player.wantsToPlay, "live: \(live)")
    }
  }

  func testTheFirstFrameStaysUntilThePictureIsBlackAndTheReelIsReadyOnceThePartStarts() async {
    let rig = ReelRig()
    rig.reel.start()
    _ = await waitUntil { rig.time.pendingSleepers == 1 }
    XCTAssertEqual(rig.covers, [true])
    XCTAssertTrue(rig.player.dateTargets.isEmpty, "the video moved before it was black")
    await rig.time.advance(by: 0.29)
    XCTAssertTrue(rig.player.dateTargets.isEmpty)
    await rig.time.advance(by: 0.02)
    _ = await waitUntil { rig.covers == [true, false] }
    XCTAssertEqual(rig.player.dateTargets.count, 1)
    await rig.finish()
    XCTAssertFalse(rig.reel.isMoving)
    XCTAssertEqual(rig.holds, [true, false])
  }

  func testAPressWhileThePictureFadesBackInGoesToTheNextPart() async {
    let rig = ReelRig()
    rig.reel.start()
    _ = await waitUntil { rig.time.pendingSleepers == 1 }
    await rig.time.advance(by: 0.31)
    _ = await waitUntil { rig.covers == [true, false] }
    await settle()
    rig.reel.skip(forward: true)
    await rig.finish()
    XCTAssertEqual(rig.started, [0, 1])
  }

  func testThreePartsPlayForTheirOwnLengthsInOrderThenTheFinishIsReported() async {
    let rig = ReelRig()
    await rig.begin()
    await rig.play(56)
    XCTAssertEqual(rig.started, [0, 1])
    await rig.play(46)
    XCTAssertEqual(rig.started, [0, 1, 2])
    XCTAssertTrue(rig.endings.isEmpty)
    await rig.play(51)
    XCTAssertEqual(rig.endings, [.finished])
    XCTAssertEqual(rig.player.dateTargets, (0 ... 2).map(rig.partDate))
    XCTAssertFalse(rig.reel.isRunning)
  }

  func testAPartEndsWhenItsDateReachesTheEndAndNotAfterACountOfSeconds() async {
    let rig = ReelRig()
    await rig.begin()
    rig.player.pause()
    await rig.play(120)
    XCTAssertEqual(rig.started, [0], "the reel moved on while the video was paused")
    rig.player.play()
    await rig.play(54)
    XCTAssertEqual(rig.started, [0])
    await rig.play(2)
    XCTAssertEqual(rig.started, [0, 1])
  }

  func testNextAndPreviousMoveBetweenParts() async {
    let rig = ReelRig()
    await rig.begin()
    rig.reel.skip(forward: true)
    await rig.finish()
    XCTAssertEqual(rig.started, [0, 1])
    XCTAssertEqual(rig.player.dateTargets.last, rig.partDate(1))
    rig.reel.skip(forward: false)
    await rig.finish()
    XCTAssertEqual(rig.started, [0, 1, 0])
    XCTAssertEqual(rig.player.dateTargets.last, rig.partDate(0))
  }

  func testPreviousOnTheFirstPartAndNextOnTheLastPartOfARecordingDoNothing() async {
    let rig = ReelRig()
    await rig.begin()
    rig.reel.skip(forward: false)
    await rig.finish()
    XCTAssertEqual(rig.player.dateTargets.count, 1)
    XCTAssertFalse(rig.reel.isMoving)
    rig.reel.skip(forward: true)
    await rig.finish()
    rig.reel.skip(forward: true)
    await rig.finish()
    XCTAssertEqual(rig.started, [0, 1, 2])
    let covers = rig.covers
    rig.reel.skip(forward: true)
    await rig.finish()
    XCTAssertEqual(rig.covers, covers, "Next on the last part faded")
    XCTAssertEqual(rig.player.dateTargets.count, 3)
    XCTAssertTrue(rig.endings.isEmpty)
    XCTAssertTrue(rig.reel.isRunning)
  }

  func testSkipsDuringAJumpAreIgnored() async {
    let rig = ReelRig()
    rig.reel.start()
    rig.reel.skip(forward: true)
    rig.reel.skip(forward: true)
    await rig.finish()
    XCTAssertEqual(rig.started, [0])
    XCTAssertEqual(rig.player.dateTargets.count, 1)
    XCTAssertEqual(rig.holds, [true, false])
  }

  func testAFailedPartIsSkipped() async {
    let rig = ReelRig()
    rig.fail(parts: [1])
    await rig.begin()
    rig.reel.skip(forward: true)
    await rig.finish()
    XCTAssertEqual(rig.started, [0, 2])
    XCTAssertEqual(rig.holds, [true, false, true, false])
    XCTAssertEqual(rig.reel.index, 2)
  }

  func testNextOnTheLastPartOfALiveVideoGoesToTheEdgeAsItIsThen() async {
    let rig = ReelRig(live: true)
    await rig.begin()
    rig.reel.skip(forward: true)
    await rig.finish()
    rig.reel.skip(forward: true)
    await rig.finish()
    XCTAssertEqual(rig.started, [0, 1, 2])
    await rig.play(30)
    rig.reel.skip(forward: true)
    await rig.finish()
    XCTAssertEqual(rig.endings, [.reachedLive])
    XCTAssertEqual(rig.player.position, ReelRig.edgePosition + 30, accuracy: 0.001)
    XCTAssertEqual(rig.covers.last, false)
    XCTAssertEqual(rig.holds.last, false)
  }

  func testALiveReelThatPlaysOutGoesToLive() async {
    let rig = ReelRig(live: true)
    await rig.begin()
    rig.reel.skip(forward: true)
    await rig.finish()
    rig.reel.skip(forward: true)
    await rig.finish()
    await rig.play(51)
    XCTAssertEqual(rig.endings, [.reachedLive])
    XCTAssertEqual(rig.player.position, rig.player.seekableRange?.upperBound ?? -1, accuracy: 0.001)
  }
}
