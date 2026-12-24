@testable import AdAstraCore
import XCTest

final class MomentsExactTests: XCTestCase {
  private func exact(_ title: String, at: Int, by offset: Double, kind: EventKind = .other) -> LaunchEvent {
    var event = Fixture.event(title, at: at, kind: kind, confirmed: kind == .landCatch)
    event.exactAt = Fixture.liftoff.addingTimeInterval(Double(at) + offset)
    return event
  }

  func testAMomentStartsAtTheExactTimeAndKeepsItsClockAndItsId() {
    let plain = Fixture.lifted(writtenAfter: 5000, events: [Fixture.event("Max Q", at: 58)])
    let precise = Fixture.lifted(writtenAfter: 5000, events: [exact("Max Q", at: 58, by: 0.4)])
    let before = Moments.list(from: plain, liveEdge: nil)[2]
    let after = Moments.list(from: precise, liveEdge: nil)[2]
    XCTAssertEqual(after.place, .date(Fixture.liftoff.addingTimeInterval(58.4)))
    XCTAssertEqual(after.startPlace, .date(Fixture.liftoff.addingTimeInterval(48.4)))
    XCTAssertEqual(after.launchSeconds, 58)
    XCTAssertEqual(after.id, before.id)
    XCTAssertEqual(before.place, .date(Fixture.liftoff.addingTimeInterval(58)))
  }

  func testTheShortVersionStartsAndEndsWithTheExactTime() {
    let events = [exact("Stage Separation", at: 160, by: -0.3, kind: .stageSeparation), exact("Catch", at: 389, by: 0.7, kind: .landCatch)]
    let reel = ClipReel(moments: Moments.list(from: Fixture.lifted(writtenAfter: 5000, events: events), liveEdge: nil), liveEdge: nil)
    XCTAssertEqual(reel.parts.map(\.start), [
      Fixture.liftoff.addingTimeInterval(-10), Fixture.liftoff.addingTimeInterval(159.7 - 10),
      Fixture.liftoff.addingTimeInterval(389.7 - 10),
    ])
    XCTAssertEqual(reel.parts.last?.end, Fixture.liftoff.addingTimeInterval(389.7 + 35))
  }

  func testAnEventIsReachedByItsExactTime() {
    let written = 58.3
    let file = Fixture.lifted(writtenAfter: written, events: [exact("Max Q", at: 58, by: 0.4)])
    XCTAssertEqual(Moments.list(from: file, liveEdge: nil).count, 2)
    XCTAssertEqual(Moments.list(from: Fixture.lifted(writtenAfter: 58.5, events: file.events), liveEdge: nil).count, 3)
  }
}
