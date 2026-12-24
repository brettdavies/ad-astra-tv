@testable import AdAstraCore
import XCTest

final class TogetherMomentsTests: XCTestCase {
  private let first = TogetherFixture.moments([("Max Q 1", 58), ("Booster Landing 1", 389)])
  private let second = TogetherFixture.moments([("Max Q 3", 58), ("Booster Landing 3", 389), ("Deorbit Burn", 900)])

  func testNextMomentIsTheEarliestMoreThanTenSecondsAheadAcrossAllPictures() {
    XCTAssertEqual(TogetherRules.nextMoment(after: -30, in: [first, second]), 0)
    XCTAssertEqual(TogetherRules.nextMoment(after: 0, in: [first, second]), 58)
    XCTAssertEqual(TogetherRules.nextMoment(after: 100, in: [first, second]), 389)
    XCTAssertEqual(TogetherRules.nextMoment(after: 390, in: [first, second]), 900)
    XCTAssertNil(TogetherRules.nextMoment(after: 900, in: [first, second]))
  }

  func testAMomentOnlyInOnePictureStillCounts() {
    XCTAssertEqual(TogetherRules.nextMoment(after: 500, in: [first, second]), 900)
    XCTAssertEqual(TogetherRules.nextMoment(after: 500, in: [first]), nil)
  }

  func testAMomentLessThanElevenSecondsAheadIsSkippedSoASecondPressMovesOn() {
    let target = TogetherRules.target(forMoment: 58)
    XCTAssertEqual(target, 48)
    XCTAssertEqual(TogetherRules.nextMoment(after: target, in: [first]), 389)
    XCTAssertEqual(TogetherRules.nextMoment(after: 46.9, in: [first]), 58)
    XCTAssertEqual(TogetherRules.nextMoment(after: 47, in: [first]), 389)
    XCTAssertEqual(TogetherRules.nextMoment(after: 47.1, in: [first]), 389)
  }

  func testStartHasNoLaunchSecondsAndIsNeverNext() {
    XCTAssertNil(first[0].launchSeconds)
    XCTAssertEqual(TogetherRules.nextMoment(after: -1000, in: [first]), 0)
  }

  func testANameShowsForTwentySecondsFromItsMoment() {
    XCTAssertNil(TogetherRules.name(at: 57.9, in: first))
    XCTAssertEqual(TogetherRules.name(at: 58, in: first), "Max Q 1")
    XCTAssertEqual(TogetherRules.name(at: 77.9, in: first), "Max Q 1")
    XCTAssertNil(TogetherRules.name(at: 78, in: first))
    XCTAssertEqual(TogetherRules.name(at: 0, in: first), "Liftoff")
  }

  func testALostLandingShowsItsPlannedNameForTwentySecondsNeverTheOutcome() {
    let lost = LaunchEvent(kind: .landCatch, title: "Booster Landing", at: 503, outcome: .lost)
    let file = TogetherFixture.file(events: [lost])
    let plain = Moments.list(from: file, liveEdge: nil)
    XCTAssertEqual(plain.last?.title, "Booster Lost")
    XCTAssertNil(TogetherRules.name(at: 502.9, in: plain))
    XCTAssertEqual(TogetherRules.name(at: 503, in: plain), "Booster Landing")
    XCTAssertEqual(TogetherRules.name(at: 522.9, in: plain), "Booster Landing")
    XCTAssertNil(TogetherRules.name(at: 523, in: plain))
    let terms = Moments.list(from: file, liveEdge: nil, words: LaunchWords(usesTerms: true, landingSite: .droneShip))
    XCTAssertEqual(TogetherRules.name(at: 510, in: terms), "ASDS Landing")
  }

  func testALostSplashdownAndACalledOffCatchShowTheirPlannedNames() {
    let events = [
      LaunchEvent(kind: .landCatch, title: "Ship Splashdown", at: 3900, outcome: .lost),
      LaunchEvent(kind: .landCatch, title: "Booster Catch", at: 400, outcome: .aborted),
    ]
    let list = Moments.list(from: TogetherFixture.file(events: events), liveEdge: nil)
    XCTAssertEqual(TogetherRules.name(at: 405, in: list), "Booster Catch")
    XCTAssertEqual(TogetherRules.name(at: 3910, in: list), "Ship Splashdown")
  }

  func testAPictureWithoutTheMomentShowsNothingAndTheLaterOfTwoOverlappingWins() {
    XCTAssertNil(TogetherRules.name(at: 900, in: first))
    XCTAssertEqual(TogetherRules.name(at: 905, in: second), "Deorbit Burn")
    let close = TogetherFixture.moments([("A", 10), ("B", 15)])
    XCTAssertEqual(TogetherRules.name(at: 16, in: close), "B")
    XCTAssertEqual(TogetherRules.name(at: 12, in: close), "A")
  }

  func testNothingShowsBeforeLiftoffOrWithNoMoments() {
    XCTAssertNil(TogetherRules.name(at: -30, in: first))
    XCTAssertNil(TogetherRules.name(at: 5, in: []))
  }
}
