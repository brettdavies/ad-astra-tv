@testable import AdAstraCore
import XCTest

final class MomentsCardTests: XCTestCase {
  private let events = [
    Fixture.event("Booster Landing", at: 389, kind: .landCatch, confirmed: true),
    Fixture.event("Payload Deploy", at: 3721),
  ]

  private func list() -> [Moment] {
    Moments.list(from: Fixture.lifted(writtenAfter: 4000, events: events), isLive: false, liveEdge: nil)
  }

  func testTheCardTimeIsTheLaunchClockAndStartShowsZero() {
    XCTAssertEqual(list().map(\.clockText), ["0:00", "T+0:00", "T+6:29", "T+1:02:01"])
  }

  func testAListedMomentShowsItsPlaceInTheVideo() {
    let file = MomentsFile(videoID: "talk-1", entries: [.init(title: "Opening", at: 0), .init(title: "Demo", at: 3725)])
    XCTAssertEqual(Moments.list(from: file).map(\.clockText), ["0:00", "1:02:05"])
  }

  func testACardReadsItsNameThenItsTimeAfterLiftoffThenWatching() {
    XCTAssertEqual(list()[2].spokenLabel(isWatching: false), "Booster Landing, 6 minutes 29 seconds after liftoff")
    XCTAssertEqual(
      list()[2].spokenLabel(isWatching: true), "Booster Landing, 6 minutes 29 seconds after liftoff, watching"
    )
    XCTAssertEqual(list()[3].spokenLabel(isWatching: false), "Payload Deploy, 1 hour 2 minutes 1 second after liftoff")
  }

  func testStartAndLiftoffReadOnlyTheirNames() {
    XCTAssertEqual(list()[0].spokenLabel(isWatching: false), "Start")
    XCTAssertEqual(list()[1].spokenLabel(isWatching: true), "Liftoff, watching")
  }

  func testAListedMomentReadsItsNameOnly() {
    let file = MomentsFile(videoID: "talk-1", entries: [.init(title: "Demo", at: 3725)])
    XCTAssertEqual(Moments.list(from: file)[0].spokenLabel(isWatching: false), "Demo")
  }
}
