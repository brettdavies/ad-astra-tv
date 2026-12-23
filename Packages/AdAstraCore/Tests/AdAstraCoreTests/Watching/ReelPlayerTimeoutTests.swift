@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class ReelPlayerTimeoutTests: XCTestCase {
  func testAJumpThatNeverFinishesEndsAtTheLimitWithTheVideoBackWhereItWas() async throws {
    let rig = ReelRig()
    let startedAt = rig.player.position
    let gate = try await rig.holdTheFirstJump()
    XCTAssertNotEqual(rig.player.position, startedAt, "the held jump did not move the video")
    await rig.time.advance(by: ReelPlayer.seekLimitSeconds - 1)
    XCTAssertTrue(rig.reel.isMoving, "the reel gave up before the limit")
    XCTAssertTrue(rig.endings.isEmpty)
    await rig.time.advance(by: 1)
    _ = await waitUntil { !rig.endings.isEmpty }
    await settle()
    XCTAssertEqual(rig.endings, [.failed])
    XCTAssertEqual(rig.holds, [true, false])
    XCTAssertEqual(rig.covers, [true, false])
    XCTAssertTrue(rig.started.isEmpty)
    XCTAssertFalse(rig.reel.isMoving)
    XCTAssertEqual(rig.player.position, startedAt, accuracy: 0.001)
    gate.release()
  }

  func testAJumpThatFinishesAfterTheLimitMovesNothingAndFadesNothing() async throws {
    let rig = ReelRig()
    let gate = try await rig.holdTheFirstJump()
    await rig.time.advance(by: ReelPlayer.seekLimitSeconds)
    _ = await waitUntil { !rig.endings.isEmpty }
    await settle()
    let restored = rig.player.position
    gate.release()
    await settle()
    XCTAssertEqual(rig.player.position, restored, accuracy: 0.001)
    XCTAssertEqual(rig.endings, [.failed])
    XCTAssertEqual(rig.covers, [true, false])
    XCTAssertEqual(rig.holds, [true, false])
    XCTAssertTrue(rig.started.isEmpty)
    XCTAssertEqual(rig.time.pendingSleepers, 0)
  }

  func testALiveEdgeSeekThatNeverFinishesEndsAtTheLimitWithTheVideoBackWhereItWas() async throws {
    let rig = ReelRig(live: true)
    rig.fail(parts: [])
    let gate = try XCTUnwrap(rig.flaky)
    await rig.begin()
    for _ in 0 ..< 2 {
      rig.reel.skip(forward: true)
      await rig.finish()
    }
    let before = rig.player.position
    gate.holdsNextPositionSeek = true
    rig.reel.skip(forward: true)
    _ = await waitUntil { rig.time.pendingSleepers == 1 }
    await rig.time.advance(by: 0.31)
    _ = await waitUntil { gate.isHoldingPositionSeek && rig.time.pendingSleepers == 1 }
    XCTAssertNotEqual(rig.player.position, before, "the held seek did not move the video")
    await rig.time.advance(by: ReelPlayer.seekLimitSeconds)
    _ = await waitUntil { !rig.endings.isEmpty }
    await settle()
    XCTAssertEqual(rig.endings, [.failed])
    XCTAssertEqual(rig.covers.last, false)
    XCTAssertEqual(rig.holds.last, false)
    XCTAssertEqual(rig.player.position, before, accuracy: 0.001)
    gate.releasePositionSeek()
    await settle()
    XCTAssertEqual(rig.player.position, before, accuracy: 0.001)
    XCTAssertEqual(rig.endings, [.failed])
  }

  func testAJumpOnAPlayerThatWasSwappedAwayIsRetriedOnTheNewOneAfterTheLimit() async throws {
    let rig = ReelRig()
    let gate = try await rig.holdTheFirstJump()
    rig.swap(to: ReelRig.makePlayer(live: false))
    await rig.time.advance(by: ReelPlayer.seekLimitSeconds)
    await rig.finish()
    XCTAssertTrue(rig.endings.isEmpty, "a swap ended the reel as a failure")
    XCTAssertEqual(rig.started, [0])
    gate.release()
    await settle()
  }
}
