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

  func testACardReadsItsShortFormsInFull() {
    let events = [
      Fixture.event("Booster Landing", at: 389, kind: .landCatch, outcome: .lost),
      Fixture.event("Ship Engine Cutoff", at: 500),
    ]
    let file = Fixture.lifted(writtenAfter: 4000, events: events)
    let words = LaunchWords(usesTerms: true, landingSite: .land)
    let list = Moments.list(from: file, isLive: false, liveEdge: nil, words: words)
    XCTAssertEqual(list.map(\.title), ["Start", "Liftoff", "Booster RUD", "SECO"])
    XCTAssertEqual(
      list[safe: 2]?.spokenLabel(isWatching: false),
      "Booster rapid unscheduled disassembly, 6 minutes 29 seconds after liftoff"
    )
    XCTAssertEqual(list[safe: 3]?.spokenLabel(isWatching: false), "second engine cutoff, 8 minutes 20 seconds after liftoff")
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
