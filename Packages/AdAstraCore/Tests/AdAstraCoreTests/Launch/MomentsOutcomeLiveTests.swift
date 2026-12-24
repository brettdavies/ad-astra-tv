@testable import AdAstraCore
import XCTest

final class MomentsOutcomeLiveTests: XCTestCase {
  private let confirmed = Fixture.event("Booster Landing", at: 200, kind: .landCatch, confirmed: true)
  private let lost = Fixture.event("Ship Catch", at: 400, kind: .landCatch, outcome: .lost)
  private var moment: Date { Fixture.liftoff.addingTimeInterval(400) }

  private func titles(isLive: Bool = true, edge: Double?, reached: Double?) -> [String] {
    let file = Fixture.lifted(writtenAfter: 5000, events: [confirmed, lost])
    return Moments.list(
      from: file, isLive: isLive, liveEdge: edge.map { Fixture.liftoff.addingTimeInterval($0) },
      reached: reached.map { Fixture.liftoff.addingTimeInterval($0) }
    ).map(\.title)
  }

  func testFiveMinutesBehindAnOutcomeItIsNotListedWhileAConfirmedLandingIs() {
    XCTAssertEqual(titles(edge: 450, reached: 100), ["Start", "Liftoff", "Booster Landing"])
  }

  func testOnceThePictureReachesItItIsListed() {
    XCTAssertEqual(titles(edge: 450, reached: 399.9), ["Start", "Liftoff", "Booster Landing"])
    XCTAssertEqual(titles(edge: 450, reached: 400), ["Start", "Liftoff", "Booster Landing", "Ship Lost"])
  }

  func testAPictureFurtherOnKeepsItListed() {
    XCTAssertEqual(titles(edge: 900, reached: 700), ["Start", "Liftoff", "Booster Landing", "Ship Lost"])
  }

  func testWithNoPictureDateEveryOutcomeIsLeftOut() {
    XCTAssertEqual(titles(edge: 900, reached: nil), ["Start", "Liftoff", "Booster Landing"])
  }

  func testAnOutcomeStillWaitsForTheLiveEdgeAsWell() {
    XCTAssertEqual(titles(edge: 399, reached: 900), ["Start", "Liftoff", "Booster Landing"])
  }

  func testARecordingListsItAtOnceWhateverWasReached() {
    let all = ["Start", "Liftoff", "Booster Landing", "Ship Lost"]
    XCTAssertEqual(titles(isLive: false, edge: nil, reached: nil), all)
    XCTAssertEqual(titles(isLive: false, edge: nil, reached: 10), all)
  }

  func testLiveVideoWithoutALiveEdgeStillListsNothing() {
    XCTAssertEqual(titles(edge: nil, reached: 900), [])
  }

  func testTheReachRuleLeavesOtherMomentsToTheLiveEdge() {
    let file = Fixture.lifted(writtenAfter: 5000, events: [Fixture.event("Max Q", at: 68), confirmed])
    let list = Moments.list(
      from: file, isLive: true, liveEdge: Fixture.liftoff.addingTimeInterval(300), reached: nil
    )
    XCTAssertEqual(list.map(\.title), ["Start", "Liftoff", "Max Q", "Booster Landing"])
  }
}
