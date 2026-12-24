@testable import AdAstraCore
import XCTest

final class StepKeeperTests: XCTestCase {
  private func reading(_ id: String, _ position: Double, clock: Double?) -> StepReading {
    StepReading(id: id, position: position, clock: clock)
  }

  private func plan(_ verdict: StepVerdict, file: StaticString = #filePath, line: UInt = #line) -> StepPlan? {
    guard case let .correct(plan) = verdict else {
      XCTFail("expected a correction, got \(verdict)", file: file, line: line)
      return nil
    }
    return plan
  }

  func testTheLargestMissIgnoresTheLeaderAndAnythingWithoutADate() {
    let readings = [reading("a", 100, clock: 10), reading("b", 200, clock: 10.3), reading("c", 5, clock: nil), reading("d", 9, clock: 9.1)]
    XCTAssertEqual(StepKeeper.largestMiss(readings, leader: "a"), 0.9, accuracy: 1e-9)
    XCTAssertEqual(StepKeeper.largestMiss([reading("a", 1, clock: 5)], leader: "a"), 0)
    XCTAssertEqual(StepKeeper.largestMiss(readings, leader: "missing"), 0)
    XCTAssertEqual(StepKeeper.largestMiss([reading("a", 1, clock: nil), reading("b", 2, clock: 4)], leader: "a"), 0)
  }

  func testTwoHundredthsOffIsLeftAloneAndThreeHundredthsIsCorrected() {
    var keeper = StepKeeper()
    let near = [reading("a", 100, clock: 10), reading("b", 300, clock: 10.015)]
    XCTAssertEqual(keeper.check(near, leader: "a", isPlaying: true, hostTime: 50), .inStep)
    let far = [reading("a", 100, clock: 10), reading("b", 300, clock: 10.03)]
    XCTAssertNotNil(plan(keeper.check(far, leader: "a", isPlaying: true, hostTime: 50)))
  }

  func testExactlyTheToleranceIsStillInStep() {
    var keeper = StepKeeper()
    let edge = [reading("a", 100, clock: 0), reading("b", 300, clock: StepKeeper.toleranceSeconds)]
    XCTAssertEqual(keeper.check(edge, leader: "a", isPlaying: true, hostTime: 50), .inStep)
    let other = [reading("a", 100, clock: StepKeeper.toleranceSeconds), reading("b", 300, clock: 0)]
    XCTAssertEqual(keeper.check(other, leader: "a", isPlaying: true, hostTime: 50), .inStep)
    XCTAssertEqual(StepKeeper.toleranceSeconds, 0.02)
  }

  func testACorrectionStartsOnlyThePicturesThatAreOffAtOneHostTimeOneSecondAhead() throws {
    var keeper = StepKeeper()
    let readings = [
      reading("a", 100, clock: 10), reading("b", 300, clock: 10.4), reading("c", 700, clock: 9.5),
      reading("d", 50, clock: 10.01),
    ]
    let plan = try XCTUnwrap(plan(keeper.check(readings, leader: "a", isPlaying: true, hostTime: 50)))
    XCTAssertEqual(plan.hostTime, 51)
    XCTAssertEqual(plan.starts.map(\.id), ["b", "c"])
    XCTAssertEqual(plan.starts[0].at, 300 - 0.4 + 1, accuracy: 1e-9)
    XCTAssertEqual(plan.starts[1].at, 700 + 0.5 + 1, accuracy: 1e-9)
  }

  func testTheLeaderIsNeverStartedAndOthersMeetIt() throws {
    var keeper = StepKeeper()
    let readings = [reading("a", 100, clock: 10), reading("b", 300, clock: 12)]
    let plan = try XCTUnwrap(plan(keeper.check(readings, leader: "b", isPlaying: true, hostTime: 0)))
    XCTAssertEqual(plan.starts, [StepStart(id: "a", at: 103)])
  }

  func testFromAPauseThereIsNoHeadStartInThePlace() throws {
    var keeper = StepKeeper()
    let readings = [reading("a", 100, clock: 10), reading("b", 300, clock: 10.5)]
    let plan = try XCTUnwrap(plan(keeper.check(readings, leader: "a", isPlaying: false, hostTime: 7)))
    XCTAssertEqual(plan.hostTime, 8)
    XCTAssertEqual(plan.starts.map(\.at), [100, 299.5])
  }

  func testAResumeThatNeedsNoCorrectionStartsEachWhereItIs() {
    let readings = [reading("a", 100, clock: 10), reading("b", 300, clock: 10.2), reading("c", 40, clock: nil)]
    let plan = StepKeeper.plan(readings, leader: "a", isPlaying: false, hostTime: 7, aligns: false)
    XCTAssertEqual(plan.hostTime, 8)
    XCTAssertEqual(plan.starts.map(\.at), [100, 300, 40])
  }

  func testAPictureWithoutADateIsLeftAloneWhenOthersAreCorrected() throws {
    var keeper = StepKeeper()
    let readings = [reading("a", 100, clock: 10), reading("b", 300, clock: 11), reading("c", 40, clock: nil)]
    let plan = try XCTUnwrap(plan(keeper.check(readings, leader: "a", isPlaying: true, hostTime: 0)))
    XCTAssertEqual(plan.starts, [StepStart(id: "b", at: 300)])
  }

  func testFromAPauseEveryPictureStillStartsTogetherEvenInACheck() throws {
    var keeper = StepKeeper()
    let readings = [reading("a", 100, clock: 10), reading("b", 300, clock: 10.5), reading("c", 40, clock: 10)]
    let plan = try XCTUnwrap(plan(keeper.check(readings, leader: "a", isPlaying: false, hostTime: 7)))
    XCTAssertEqual(plan.starts.map(\.id), ["a", "b", "c"])
  }

  func testAtMostTwoCorrectionsThenTheCheckIsLeftUntilAStartOrAFreshCheck() {
    var keeper = StepKeeper()
    let off = [reading("a", 100, clock: 10), reading("b", 300, clock: 10.1)]
    XCTAssertNotNil(plan(keeper.check(off, leader: "a", isPlaying: true, hostTime: 200)))
    XCTAssertNotNil(plan(keeper.check(off, leader: "a", isPlaying: true, hostTime: 201.5)))
    XCTAssertEqual(keeper.check(off, leader: "a", isPlaying: true, hostTime: 203), .inStep)
    XCTAssertEqual(keeper.lastStart, 201.5)
  }

  func testAStartFromOutsideTheCheckGivesTwoMoreCorrections() {
    var keeper = StepKeeper()
    let off = [reading("a", 100, clock: 10), reading("b", 300, clock: 10.1)]
    _ = keeper.check(off, leader: "a", isPlaying: true, hostTime: 200)
    _ = keeper.check(off, leader: "a", isPlaying: true, hostTime: 201.5)
    keeper.started(at: 210)
    XCTAssertNotNil(plan(keeper.check(off, leader: "a", isPlaying: true, hostTime: 211.5)))
    XCTAssertNotNil(plan(keeper.check(off, leader: "a", isPlaying: true, hostTime: 213)))
    XCTAssertEqual(keeper.check(off, leader: "a", isPlaying: true, hostTime: 214.5), .inStep)
  }

  func testAnInStepResultAndAGiveUpBothRenewTheCorrections() {
    var keeper = StepKeeper()
    let off = [reading("a", 100, clock: 10), reading("b", 300, clock: 10.1)]
    let near = [reading("a", 100, clock: 10), reading("b", 300, clock: 10.01)]
    _ = keeper.check(off, leader: "a", isPlaying: true, hostTime: 200)
    XCTAssertEqual(keeper.check(near, leader: "a", isPlaying: true, hostTime: 202), .inStep)
    _ = keeper.check(off, leader: "a", isPlaying: true, hostTime: 204)
    _ = keeper.check(off, leader: "a", isPlaying: true, hostTime: 206)
    XCTAssertEqual(keeper.check(off, leader: "a", isPlaying: true, hostTime: 208), .inStep)
    XCTAssertNotNil(plan(keeper.check(off, leader: "a", isPlaying: true, hostTime: 210)))
  }

  func testNothingIsComparedForAMomentAndAHalfAfterAStart() {
    var keeper = StepKeeper()
    keeper.started(at: 100)
    let off = [reading("a", 100, clock: 10), reading("b", 300, clock: 11)]
    XCTAssertEqual(keeper.check(off, leader: "a", isPlaying: true, hostTime: 101.4), .settling)
    XCTAssertEqual(keeper.check(off, leader: "a", isPlaying: true, hostTime: 100), .settling)
    XCTAssertNotNil(plan(keeper.check(off, leader: "a", isPlaying: true, hostTime: 101.5)))
  }

  func testTwoCorrectionsInARowEachWaitTheirOwnSettlingTime() throws {
    var keeper = StepKeeper()
    let off = [reading("a", 100, clock: 10), reading("b", 300, clock: 11)]
    let one = try XCTUnwrap(plan(keeper.check(off, leader: "a", isPlaying: true, hostTime: 200)))
    XCTAssertEqual(one.hostTime, 201)
    XCTAssertEqual(keeper.check(off, leader: "a", isPlaying: true, hostTime: 200.5), .settling)
    XCTAssertEqual(keeper.check(off, leader: "a", isPlaying: true, hostTime: 201.4), .settling)
    let two = try XCTUnwrap(plan(keeper.check(off, leader: "a", isPlaying: true, hostTime: 201.5)))
    XCTAssertEqual(two.hostTime, 202.5)
  }

  func testMoreThanFiveSecondsOffStartsEverythingAgainAtTheLeadersSecond() {
    var keeper = StepKeeper()
    let far = [reading("a", 100, clock: 10), reading("b", 300, clock: 15.1)]
    XCTAssertEqual(keeper.check(far, leader: "a", isPlaying: true, hostTime: 0), .startAgain(clock: 10))
    let behind = [reading("a", 100, clock: 10), reading("b", 300, clock: 3)]
    XCTAssertEqual(keeper.check(behind, leader: "a", isPlaying: true, hostTime: 0), .startAgain(clock: 10))
  }

  func testExactlyFiveSecondsOffIsStillAnOrdinaryCorrection() {
    var keeper = StepKeeper()
    let edge = [reading("a", 100, clock: 10), reading("b", 300, clock: 15)]
    XCTAssertNotNil(plan(keeper.check(edge, leader: "a", isPlaying: true, hostTime: 0)))
  }

  func testAStartAgainDoesNotCountAsAStartUntilTheFullStartReportsIt() {
    var keeper = StepKeeper()
    let far = [reading("a", 100, clock: 10), reading("b", 300, clock: 40)]
    _ = keeper.check(far, leader: "a", isPlaying: true, hostTime: 10)
    XCTAssertNil(keeper.lastStart)
    keeper.started(at: 12)
    XCTAssertEqual(keeper.lastStart, 12)
  }

  func testWithOnlyOnePictureOrNoLeaderDateThereIsNothingToCorrect() {
    var keeper = StepKeeper()
    XCTAssertEqual(keeper.check([reading("a", 1, clock: 3)], leader: "a", isPlaying: true, hostTime: 0), .inStep)
    XCTAssertEqual(keeper.check([], leader: "a", isPlaying: true, hostTime: 0), .inStep)
    let dateless = [reading("a", 1, clock: nil), reading("b", 2, clock: 9)]
    XCTAssertEqual(keeper.check(dateless, leader: "a", isPlaying: true, hostTime: 0), .inStep)
  }
}
