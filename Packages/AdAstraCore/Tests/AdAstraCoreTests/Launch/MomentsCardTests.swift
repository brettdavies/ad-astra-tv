@testable import AdAstraCore
import XCTest

final class MomentsCardTests: XCTestCase {
  private let events = [
    Fixture.event("Booster Landing", at: 389, kind: .landCatch, confirmed: true),
    Fixture.event("Payload Deploy", at: 3721),
  ]

  private func list(words: LaunchWords = LaunchWords()) -> [Moment] {
    Moments.list(from: Fixture.lifted(writtenAfter: 4000, events: events), isLive: false, liveEdge: nil, words: words)
  }

  func testTheCardSaysInPlainWordsHowLongAfterLiftoffAndStartAndLiftoffHaveNoTime() {
    XCTAssertEqual(list().map(\.clockText), ["", "", "6:29 after liftoff", "1:02:01 after liftoff"])
  }

  func testWithTermsOnTheCardShowsAndReadsTheLaunchClock() {
    let list = list(words: LaunchWords(usesTerms: true))
    XCTAssertEqual(list.map(\.clockText), ["", "", "T+6:29", "T+1:02:01"])
    XCTAssertEqual(list[2].spokenLabel(isWatching: false), "Booster Landing, T plus 6 minutes 29 seconds")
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
      "Booster rapid unscheduled disassembly, T plus 6 minutes 29 seconds"
    )
    XCTAssertEqual(list[safe: 3]?.spokenLabel(isWatching: false), "second engine cutoff, T plus 8 minutes 20 seconds")
  }

  func testStartAndLiftoffReadOnlyTheirNames() {
    XCTAssertEqual(list()[0].spokenLabel(isWatching: false), "Start")
    for terms in [false, true] {
      let liftoff = list(words: LaunchWords(usesTerms: terms))[1]
      XCTAssertEqual(liftoff.spokenLabel(isWatching: false), "Liftoff")
      XCTAssertEqual(liftoff.spokenLabel(isWatching: true), "Liftoff, watching")
    }
  }

  func testAListedMomentReadsItsNameOnly() {
    let file = MomentsFile(videoID: "talk-1", entries: [.init(title: "Demo", at: 3725)])
    XCTAssertEqual(Moments.list(from: file)[0].spokenLabel(isWatching: false), "Demo")
  }
}
