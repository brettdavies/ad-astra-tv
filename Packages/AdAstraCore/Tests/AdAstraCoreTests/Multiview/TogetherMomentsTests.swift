@testable import AdAstraCore
import XCTest

final class TogetherMomentsTests: XCTestCase {
  private let zero = TogetherFixture.liftoff
  private let first = TogetherFixture.moments([("Max Q 1", 58), ("Booster Landing 1", 389)])
  private let second = TogetherFixture.moments([("Max Q 3", 58), ("Booster Landing 3", 389), ("Deorbit Burn", 900)])

  private func pictures(_ lists: [Moment]...) -> [(zero: Date, moments: [Moment])] {
    lists.map { (zero: zero, moments: $0) }
  }

  func testNextMomentIsTheEarliestMoreThanTenSecondsAheadAcrossAllPictures() {
    XCTAssertEqual(TogetherRules.nextMoment(after: -30, in: pictures(first, second)), 0)
    XCTAssertEqual(TogetherRules.nextMoment(after: 0, in: pictures(first, second)), 58)
    XCTAssertEqual(TogetherRules.nextMoment(after: 100, in: pictures(first, second)), 389)
    XCTAssertEqual(TogetherRules.nextMoment(after: 390, in: pictures(first, second)), 900)
    XCTAssertNil(TogetherRules.nextMoment(after: 900, in: pictures(first, second)))
  }

  func testAMomentOnlyInOnePictureStillCounts() {
    XCTAssertEqual(TogetherRules.nextMoment(after: 500, in: pictures(first, second)), 900)
    XCTAssertEqual(TogetherRules.nextMoment(after: 500, in: pictures(first)), nil)
  }

  func testAMomentLessThanElevenSecondsAheadIsSkippedSoASecondPressMovesOn() {
    let target = TogetherRules.target(forMoment: 58)
    XCTAssertEqual(target, 48)
    XCTAssertEqual(TogetherRules.nextMoment(after: target, in: pictures(first)), 389)
    XCTAssertEqual(TogetherRules.nextMoment(after: 46.9, in: pictures(first)), 58)
    XCTAssertEqual(TogetherRules.nextMoment(after: 47, in: pictures(first)), 389)
    XCTAssertEqual(TogetherRules.nextMoment(after: 47.1, in: pictures(first)), 389)
  }

  func testStartHasNoLaunchSecondsAndIsNeverNext() {
    XCTAssertNil(first[0].launchSeconds)
    XCTAssertEqual(TogetherRules.nextMoment(after: -1000, in: pictures(first)), 0)
  }

  func testANameShowsForTwentySecondsFromItsMoment() {
    XCTAssertNil(TogetherRules.name(at: 57.9, in: first, zero: zero))
    XCTAssertEqual(TogetherRules.name(at: 58, in: first, zero: zero), "Max Q 1")
    XCTAssertEqual(TogetherRules.name(at: 77.9, in: first, zero: zero), "Max Q 1")
    XCTAssertNil(TogetherRules.name(at: 78, in: first, zero: zero))
    XCTAssertEqual(TogetherRules.name(at: 0, in: first, zero: zero), "Liftoff")
  }

  func testALostLandingShowsItsPlannedNameForTwentySecondsNeverTheOutcome() {
    let lost = LaunchEvent(kind: .landCatch, title: "Booster Landing", at: 503, outcome: .lost)
    let file = TogetherFixture.file(events: [lost])
    let plain = Moments.list(from: file, liveEdge: nil)
    XCTAssertEqual(plain.last?.title, "Booster Lost")
    XCTAssertNil(TogetherRules.name(at: 502.9, in: plain, zero: zero))
    XCTAssertEqual(TogetherRules.name(at: 503, in: plain, zero: zero), "Booster Landing")
    XCTAssertEqual(TogetherRules.name(at: 522.9, in: plain, zero: zero), "Booster Landing")
    XCTAssertNil(TogetherRules.name(at: 523, in: plain, zero: zero))
    let terms = Moments.list(from: file, liveEdge: nil, words: LaunchWords(usesTerms: true, landingSite: .droneShip))
    XCTAssertEqual(TogetherRules.name(at: 510, in: terms, zero: zero), "ASDS Landing")
  }

  func testALostSplashdownAndACalledOffCatchShowTheirPlannedNames() {
    let events = [
      LaunchEvent(kind: .landCatch, title: "Ship Splashdown", at: 3900, outcome: .lost),
      LaunchEvent(kind: .landCatch, title: "Booster Catch", at: 400, outcome: .aborted),
    ]
    let list = Moments.list(from: TogetherFixture.file(events: events), liveEdge: nil)
    XCTAssertEqual(TogetherRules.name(at: 405, in: list, zero: zero), "Booster Catch")
    XCTAssertEqual(TogetherRules.name(at: 3910, in: list, zero: zero), "Ship Splashdown")
  }

  func testAPictureWithoutTheMomentShowsNothingAndTheLaterOfTwoOverlappingWins() {
    XCTAssertNil(TogetherRules.name(at: 900, in: first, zero: zero))
    XCTAssertEqual(TogetherRules.name(at: 905, in: second, zero: zero), "Deorbit Burn")
    let close = TogetherFixture.moments([("A", 10), ("B", 15)])
    XCTAssertEqual(TogetherRules.name(at: 16, in: close, zero: zero), "B")
    XCTAssertEqual(TogetherRules.name(at: 12, in: close, zero: zero), "A")
  }

  func testNothingShowsBeforeLiftoffOrWithNoMoments() {
    XCTAssertNil(TogetherRules.name(at: -30, in: first, zero: zero))
    XCTAssertNil(TogetherRules.name(at: 5, in: [], zero: zero))
  }

  private func exactMoments(_ title: String, at: Int, by offset: Double) -> [Moment] {
    var event = LaunchEvent(title: title, at: at)
    event.exactAt = zero.addingTimeInterval(Double(at) + offset)
    return Moments.list(from: TogetherFixture.file(events: [event]), liveEdge: nil)
  }

  func testANameShowsFromTheExactInstantAndNotBefore() {
    let exact = exactMoments("Max Q", at: 58, by: 0.4)
    XCTAssertNil(TogetherRules.name(at: 58.3, in: exact, zero: zero))
    XCTAssertEqual(TogetherRules.name(at: 58.5, in: exact, zero: zero), "Max Q")
    XCTAssertEqual(TogetherRules.name(at: 78.3, in: exact, zero: zero), "Max Q")
    XCTAssertNil(TogetherRules.name(at: 78.5, in: exact, zero: zero))
  }

  func testAMomentCountsFromItsOwnPicturesZeroAndLiftoffAlwaysAtNothing() throws {
    let later = zero.addingTimeInterval(0.4)
    let list = pictures(first) + [(zero: later, moments: second)]
    XCTAssertEqual(try XCTUnwrap(TogetherRules.nextMoment(after: 0, in: list)), 57.6, accuracy: 1e-6)
    XCTAssertEqual(TogetherRules.nextMoment(after: -30, in: [(zero: later, moments: first)]), 0)
    XCTAssertEqual(TogetherRules.name(at: 0, in: first, zero: later), "Liftoff")
    XCTAssertNil(TogetherRules.name(at: 57.5, in: first, zero: later))
    XCTAssertEqual(TogetherRules.name(at: 57.7, in: first, zero: later), "Max Q 1")
  }

  func testTheNextMomentIsTheExactInstantNotTheWholeSecond() throws {
    let exact = exactMoments("Max Q", at: 58, by: 0.4)
    XCTAssertEqual(try XCTUnwrap(TogetherRules.nextMoment(after: 0, in: pictures(exact))), 58.4, accuracy: 1e-6)
  }
}
