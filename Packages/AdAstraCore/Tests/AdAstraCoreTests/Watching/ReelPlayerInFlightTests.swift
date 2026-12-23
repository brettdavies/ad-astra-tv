@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class ReelPlayerInFlightTests: XCTestCase {
  private func holdTheFirstJump(_ rig: ReelRig) async throws -> FlakyPlayer {
    rig.fail(parts: [])
    let gate = try XCTUnwrap(rig.flaky)
    gate.holdsDateSeeks = true
    rig.reel.start()
    _ = await waitUntil { rig.time.pendingSleepers == 1 }
    await rig.time.advance(by: 0.31)
    _ = await waitUntil { gate.isHolding }
    XCTAssertEqual(rig.holds, [true])
    XCTAssertEqual(rig.covers, [true])
    return gate
  }

  func testStoppingWhileTheJumpIsInFlightReleasesTheHoldAndTheCoverAndSeeksNoMore() async throws {
    let rig = ReelRig()
    let gate = try await holdTheFirstJump(rig)
    rig.reel.stop()
    XCTAssertEqual(rig.holds, [true, false])
    XCTAssertEqual(rig.covers, [true, false])
    XCTAssertEqual(rig.endings, [.stopped])
    gate.release()
    await settle()
    XCTAssertEqual(gate.dateTargets.count, 1)
    XCTAssertTrue(rig.started.isEmpty)
    XCTAssertFalse(rig.reel.isMoving)
  }

  func testClosingWhileTheJumpIsInFlightEndsNothingAndReleasesTheHoldAndTheCover() async throws {
    let rig = ReelRig()
    let gate = try await holdTheFirstJump(rig)
    rig.reel.close()
    XCTAssertEqual(rig.holds, [true, false])
    XCTAssertEqual(rig.covers, [true, false])
    XCTAssertTrue(rig.endings.isEmpty)
    gate.release()
    await settle()
    XCTAssertEqual(gate.dateTargets.count, 1)
    XCTAssertTrue(rig.started.isEmpty)
  }

  func testStoppingWhileTheLastPartsJumpIsInFlightNeverGoesToTheLiveEdge() async throws {
    let rig = ReelRig(live: true)
    rig.fail(parts: [])
    let gate = try XCTUnwrap(rig.flaky)
    await rig.begin()
    rig.reel.skip(forward: true)
    await rig.finish()
    gate.holdsDateSeeks = true
    rig.reel.skip(forward: true)
    _ = await waitUntil { rig.time.pendingSleepers == 1 }
    await rig.time.advance(by: 0.31)
    _ = await waitUntil { gate.isHolding }
    rig.reel.stop()
    gate.release()
    await settle()
    XCTAssertEqual(rig.endings, [.stopped])
    XCTAssertLessThan(rig.player.position, ReelRig.edgePosition - 50, "the reel went to live after Stop")
  }

  func testAMoveThatLandsDuringTheFadeOutEndsTheReelAndTheJumpNeverRuns() async {
    let rig = ReelRig()
    await rig.begin()
    rig.reel.skip(forward: true)
    _ = await waitUntil { rig.time.pendingSleepers == 1 }
    _ = await rig.player.seek(to: ReelRig.liftoffPosition + 600, tolerance: 0)
    await rig.finish()
    XCTAssertEqual(rig.endings, [.movedAway])
    XCTAssertEqual(rig.player.dateTargets.count, 1)
    XCTAssertEqual(rig.player.position, ReelRig.liftoffPosition + 600, accuracy: 0.001)
    XCTAssertEqual(rig.covers.last, false)
    XCTAssertEqual(rig.holds, [true, false])
  }

  func testSkippingBackOntoAPartThatFailsStaysWhereItIsAndKeepsRunning() async {
    let rig = ReelRig()
    rig.fail(parts: [0])
    await rig.begin()
    XCTAssertEqual(rig.started, [1])
    rig.reel.skip(forward: false)
    await rig.finish()
    XCTAssertEqual(rig.reel.index, 1)
    XCTAssertTrue(rig.reel.isRunning)
    XCTAssertEqual(rig.holds, [true, false, true, false])
    XCTAssertEqual(rig.covers.last, false)
    await rig.play(3)
    XCTAssertTrue(rig.endings.isEmpty)
  }

  func testCatchUpThatCannotReachTheEdgeEndsFailedAndNeverClaimsLive() async {
    let rig = ReelRig(live: true)
    await rig.begin()
    rig.reel.skip(forward: true)
    await rig.finish()
    rig.reel.skip(forward: true)
    await rig.finish()
    rig.player.seeksSucceed = false
    rig.reel.skip(forward: true)
    await rig.finish()
    XCTAssertEqual(rig.endings, [.failed])
    let second = ReelRig(live: true)
    await second.begin()
    second.player.seekableRange = nil
    second.reel.skip(forward: true)
    await second.finish()
    second.reel.skip(forward: true)
    await second.finish()
    second.reel.skip(forward: true)
    await second.finish()
    XCTAssertEqual(second.endings, [.failed])
  }
}
