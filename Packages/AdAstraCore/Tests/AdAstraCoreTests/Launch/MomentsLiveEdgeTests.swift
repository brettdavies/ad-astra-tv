@testable import AdAstraCore
import XCTest

final class MomentsLiveEdgeTests: XCTestCase {
  private let events = [
    Fixture.event("Max Q", at: 58),
    Fixture.event("Hot-staging", at: 140, kind: .stageSeparation),
    Fixture.event("Booster Catch", at: 389, kind: .landCatch, confirmed: true, before: 30),
  ]

  private func titles(_ moments: [Moment]) -> [String] { moments.map(\.title) }

  func testTheLiveEdgeIsTheDateOfTheEndOfTheSeekableRange() {
    let now = Fixture.liftoff.addingTimeInterval(500)
    let edge = Moments.liveEdge(currentDate: now, position: 90, seekable: 20 ... 150)
    XCTAssertEqual(edge, now.addingTimeInterval(60))
  }

  func testNoDateOrNoRangeOrAnUnreadablePositionGivesNoLiveEdge() {
    let now = Fixture.liftoff
    XCTAssertNil(Moments.liveEdge(currentDate: nil, position: 90, seekable: 20 ... 150))
    XCTAssertNil(Moments.liveEdge(currentDate: now, position: 90, seekable: nil))
    XCTAssertNil(Moments.liveEdge(currentDate: now, position: .nan, seekable: 20 ... 150))
    XCTAssertNil(Moments.liveEdge(currentDate: now, position: .infinity, seekable: 20 ... 150))
  }

  func testARecordingListsEverythingWhateverTheEdge() {
    let file = Fixture.lifted(writtenAfter: 400, events: events)
    let all = ["Start", "Liftoff", "Max Q", "Hot-staging", "Booster Catch"]
    XCTAssertEqual(titles(Moments.list(from: file, isLive: false, liveEdge: nil)), all)
    XCTAssertEqual(titles(Moments.list(from: file, isLive: false, liveEdge: Fixture.liftoff)), all)
  }

  func testLiveVideoWithoutADateListsNothing() {
    let file = Fixture.lifted(writtenAfter: 400, events: events)
    XCTAssertTrue(Moments.list(from: file, isLive: true, liveEdge: nil).isEmpty)
  }

  func testLiveVideoListsNothingAheadOfTheEdge() {
    let file = Fixture.lifted(writtenAfter: 400, events: events)
    let edge = Fixture.liftoff.addingTimeInterval(100)
    XCTAssertEqual(titles(Moments.list(from: file, isLive: true, liveEdge: edge)), ["Start", "Liftoff", "Max Q"])
  }

  func testStartOnLiveGoesToTheLowerEndOfTheSeekableRange() throws {
    let file = Fixture.lifted(writtenAfter: 400, events: events)
    let start = try XCTUnwrap(Moments.list(from: file, isLive: false, liveEdge: nil).first)
    XCTAssertEqual(Moments.target(of: start, isLive: true, seekable: 120 ... 900), .position(120))
    XCTAssertEqual(Moments.target(of: start, isLive: false, seekable: nil), .position(0))
    XCTAssertNil(Moments.target(of: start, isLive: true, seekable: nil))
  }

  func testEveryOtherMomentGoesToItsEarlyPlaceLiveOrNot() throws {
    let file = Fixture.lifted(writtenAfter: 400, events: events)
    let liftoff = try XCTUnwrap(Moments.list(from: file, isLive: false, liveEdge: nil)[safe: 1])
    let early = VideoPlace.date(Fixture.liftoff.addingTimeInterval(-10))
    XCTAssertEqual(Moments.target(of: liftoff, isLive: true, seekable: 120 ... 900), early)
    XCTAssertEqual(Moments.target(of: liftoff, isLive: false, seekable: nil), early)
  }

  func testTheLiveStartReadsAsWatchingOnlyNearTheLowerEnd() {
    let file = Fixture.lifted(writtenAfter: 400, events: events)
    let list = Moments.list(from: file, isLive: true, liveEdge: Fixture.liftoff.addingTimeInterval(1000))
    let nearStart = Moments.watching(in: list, date: nil, position: Moments.offset(position: 130, isLive: true, seekable: 120 ... 900))
    XCTAssertEqual(nearStart, "start")
    let later = Moments.watching(in: list, date: nil, position: Moments.offset(position: 500, isLive: true, seekable: 120 ... 900))
    XCTAssertNil(later)
    XCTAssertEqual(Moments.offset(position: 130, isLive: false, seekable: 120 ... 900), 130)
  }
}
