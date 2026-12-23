@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class ReelPlayerSeekTests: XCTestCase {
  private func rigWithPositionSeekPlayer(range: ClosedRange<Double>? = nil) -> (ReelRig, PositionSeekPlayer) {
    let rig = ReelRig(live: true)
    if let range { rig.player.seekableRange = range }
    let stream = PositionSeekPlayer(rig.player, failing: [])
    rig.active = stream
    return (rig, stream)
  }

  func testAGapBetweenHereAndThePartIsCorrectedAndThePartStartsOnItsDate() async throws {
    let (rig, stream) = rigWithPositionSeekPlayer()
    stream.gap = (at: 700, seconds: 40)
    let target = rig.partDate(0)
    let origin = try XCTUnwrap(rig.player.dateOrigin)
    await rig.begin()
    let byPosition = target.timeIntervalSince(origin)
    XCTAssertEqual(rig.player.seekTargets, [byPosition, byPosition - 40])
    XCTAssertTrue(rig.player.dateTargets.isEmpty, "the jump used a date seek")
    XCTAssertEqual(stream.currentDate, target)
    XCTAssertEqual(rig.started, [0])
    XCTAssertTrue(rig.endings.isEmpty)
    XCTAssertEqual(rig.holds, [true, false])
    XCTAssertEqual(rig.covers, [true, false])
  }

  func testAPartPastTheEndOfTheStreamIsNeverClaimedAndTheVideoGoesBackWhereItWas() async {
    let (rig, stream) = rigWithPositionSeekPlayer(range: 0 ... 900)
    let startedAt = rig.player.position
    await rig.begin()
    XCTAssertEqual(rig.endings, [.failed])
    XCTAssertTrue(rig.started.isEmpty)
    XCTAssertEqual(rig.holds, [true, false])
    XCTAssertEqual(rig.covers, [true, false])
    XCTAssertEqual(rig.player.position, startedAt, accuracy: 0.001)
    XCTAssertTrue(stream.dateTargets.isEmpty)
    XCTAssertFalse(rig.reel.isRunning)
  }
}
