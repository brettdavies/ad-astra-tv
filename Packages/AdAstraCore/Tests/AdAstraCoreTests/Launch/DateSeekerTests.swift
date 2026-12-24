@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class DateSeekerTests: XCTestCase {
  private let target = Fixture.liftoff.addingTimeInterval(-10)

  func testAJumpThatLandsOnTheDateNeedsNoCorrection() async {
    let player = GapPlayer()
    let reached = await DateSeeker(player: player).jump(to: target)
    XCTAssertTrue(reached)
    XCTAssertEqual(player.dateTargets, [target])
    XCTAssertTrue(player.secondTargets.isEmpty)
  }

  func testAJumpThatMissesByATenthOfASecondNeedsNoCorrection() async {
    let player = GapPlayer()
    player.firstDateJumpLandsLate = 0.1
    let reached = await DateSeeker(player: player).jump(to: target)
    XCTAssertTrue(reached)
    XCTAssertTrue(player.secondTargets.isEmpty)
  }

  func testAMissOfJustOverASecondIsCorrected() async {
    let player = GapPlayer()
    player.firstDateJumpLandsLate = 1.01
    let reached = await DateSeeker(player: player).jump(to: target)
    XCTAssertTrue(reached)
    XCTAssertEqual(player.secondTargets.count, 1)
  }

  func testAJumpThatLandsOneHundredThirtyEightSecondsLateIsCorrectedByOneSeekBack() async {
    let player = GapPlayer()
    player.firstDateJumpLandsLate = 138
    let reached = await DateSeeker(player: player).jump(to: target)
    XCTAssertTrue(reached)
    XCTAssertEqual(player.dateTargets.count, 1)
    XCTAssertEqual(player.secondTargets, [-10])
    XCTAssertEqual(player.tolerances, [0])
    XCTAssertEqual(player.currentDate, target)
  }

  func testALateLandingIsCorrectedEvenWhenTheSeekReportedSuccessAndAnEarlyOneToo() async {
    let player = GapPlayer()
    player.firstDateJumpLandsLate = -40
    let reached = await DateSeeker(player: player).jump(to: target)
    XCTAssertTrue(reached)
    XCTAssertEqual(player.secondTargets, [-10])
  }

  func testAPlayerThatNeverLandsGetsThreeCorrectionsThenGoesBackAndReportsFailure() async {
    let fake = FakePlayer()
    fake.dateOrigin = Fixture.liftoff
    fake.position = 500
    fake.seekLandsOff = 40
    let reached = await DateSeeker(player: fake).jump(to: target)
    XCTAssertFalse(reached)
    XCTAssertEqual(fake.dateTargets.count, 1)
    XCTAssertEqual(fake.seekTargets.count, 4)
    XCTAssertEqual(fake.seekTargets.last, 500)
  }

  func testGoingBackAfterFailureUsesAZeroToleranceSeekToThePositionFromBeforeTheJump() async {
    let player = GapPlayer()
    player.firstDateJumpLandsLate = 138
    player.secondsSeekLandsOff = 20
    let reached = await DateSeeker(player: player).jump(to: target)
    XCTAssertFalse(reached)
    XCTAssertEqual(player.secondTargets.count, 4)
    XCTAssertEqual(player.secondTargets.last, 500)
    XCTAssertEqual(Set(player.tolerances), [0])
  }

  func testNoCurrentDateMeansFailureAndAReturnToTheStart() async {
    let player = GapPlayer()
    player.hasDates = false
    let reached = await DateSeeker(player: player).jump(to: target)
    XCTAssertFalse(reached)
    XCTAssertEqual(player.secondTargets, [500])
  }

  func testASeekThatDoesNotHappenIsJudgedByTheDateNotByWhatItReported() async {
    let fake = FakePlayer()
    fake.dateOrigin = Fixture.liftoff
    fake.position = 500
    fake.seeksSucceed = false
    let reached = await DateSeeker(player: fake).jump(to: target)
    XCTAssertFalse(reached)
    XCTAssertEqual(fake.position, 500)
  }

  func testACancelledJumpDoesNothing() async {
    let player = GapPlayer()
    let task = Task { @MainActor in await DateSeeker(player: player).jump(to: target) }
    task.cancel()
    let reached = await task.value
    XCTAssertFalse(reached)
    XCTAssertTrue(player.dateTargets.isEmpty)
    XCTAssertTrue(player.secondTargets.isEmpty)
  }

  func testAPositionThatIsNotANumberIsNeverSoughtBackTo() async {
    let player = GapPlayer()
    player.position = .nan
    player.hasDates = false
    let reached = await DateSeeker(player: player).jump(to: target)
    XCTAssertFalse(reached)
    XCTAssertTrue(player.secondTargets.isEmpty)
  }

  func testASeekThatReportsFailureButLandsOnTheDateCountsAsReached() async {
    let player = GapPlayer()
    player.reportsSuccess = false
    let reached = await DateSeeker(player: player).jump(to: target)
    XCTAssertTrue(reached)
    XCTAssertTrue(player.secondTargets.isEmpty)
  }

  func testALandingOnTheSecondOrThirdCorrectionCounts() async {
    for misses in [[30.0, 0], [30.0, 20, 0]] {
      let player = GapPlayer()
      player.firstDateJumpLandsLate = 138
      player.correctionLandsOff = misses
      let reached = await DateSeeker(player: player).jump(to: target)
      XCTAssertTrue(reached)
      XCTAssertEqual(player.secondTargets.count, misses.count)
    }
  }

  func testAMissOfExactlyOneSecondEitherWayIsAcceptedAndOneHundredthMoreIsNot() async {
    for late in [1.0, -1.0] {
      let player = GapPlayer()
      player.firstDateJumpLandsLate = late
      let reached = await DateSeeker(player: player).jump(to: target)
      XCTAssertTrue(reached)
      XCTAssertTrue(player.secondTargets.isEmpty)
    }
    let player = GapPlayer()
    player.firstDateJumpLandsLate = -1.01
    let reached = await DateSeeker(player: player).jump(to: target)
    XCTAssertTrue(reached)
    XCTAssertEqual(player.secondTargets.count, 1)
  }

  func testAJumpCancelledDuringItsSeekLeavesThePlayerWhereTheNewerJumpPutIt() async {
    let player = GapPlayer()
    player.firstDateJumpLandsLate = 138
    var task: Task<Bool, Never>?
    player.onDateSeek = { task?.cancel() }
    task = Task { @MainActor in await DateSeeker(player: player).jump(to: target) }
    let reached = await task?.value
    XCTAssertEqual(reached, false)
    XCTAssertTrue(player.secondTargets.isEmpty)
  }

  func testAMissOfATenthIsCorrectedWhenTheAimIsAHundredthAndNotByDefault() async {
    let aimed = GapPlayer()
    aimed.firstDateJumpLandsLate = 0.1
    let reached = await DateSeeker(player: aimed).jump(to: target, within: 0.01)
    XCTAssertTrue(reached)
    XCTAssertEqual(aimed.secondTargets.count, 1)
    XCTAssertEqual(aimed.tolerances, [0])
    XCTAssertEqual(try XCTUnwrap(aimed.currentDate).timeIntervalSince(target), 0, accuracy: 1e-6)
    let byDefault = GapPlayer()
    byDefault.firstDateJumpLandsLate = 0.1
    let plain = await DateSeeker(player: byDefault).jump(to: target)
    XCTAssertTrue(plain)
    XCTAssertTrue(byDefault.secondTargets.isEmpty)
  }

  func testThreeCorrectionsThatStayFiftyMillisecondsOffStillCount() async {
    let player = GapPlayer()
    player.firstDateJumpLandsLate = 0.1
    player.correctionLandsOff = [0.05, 0.05, 0.05]
    let reached = await DateSeeker(player: player).jump(to: target, within: 0.01)
    XCTAssertTrue(reached)
    XCTAssertEqual(player.secondTargets.count, DateSeeker.corrections)
    XCTAssertEqual(player.currentDate?.timeIntervalSince(target) ?? 9, 0.05, accuracy: 1e-6)
  }

  func testAMissOfTwoSecondsThatStaysStillFailsAndGoesBack() async {
    let player = GapPlayer()
    player.firstDateJumpLandsLate = 138
    player.secondsSeekLandsOff = 2
    let reached = await DateSeeker(player: player).jump(to: target, within: 0.01)
    XCTAssertFalse(reached)
    XCTAssertEqual(player.secondTargets.count, DateSeeker.corrections + 1)
    XCTAssertEqual(player.secondTargets.last, 500)
  }

  func testAMissJustOverASecondAfterTheLastCorrectionStillFailsWithAFinerAim() async {
    let player = GapPlayer()
    player.firstDateJumpLandsLate = 138
    player.secondsSeekLandsOff = 1.01
    let reached = await DateSeeker(player: player).jump(to: target, within: 0.01)
    XCTAssertFalse(reached)
  }
}
