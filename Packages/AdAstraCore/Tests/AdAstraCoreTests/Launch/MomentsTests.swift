@testable import AdAstraCore
import XCTest

final class MomentsTests: XCTestCase {
  private let events = [
    Fixture.event("Max Q", at: 58),
    Fixture.event("Hot-staging", at: 140, kind: .stageSeparation),
    Fixture.event("Booster Catch", at: 389, kind: .landCatch, confirmed: true, before: 30),
    Fixture.event("Ship Catch", at: 81129, kind: .landCatch),
  ]

  private func titles(_ moments: [Moment]) -> [String] { moments.map(\.title) }

  func testAFileThatHasNotLiftedOffListsNothing() {
    XCTAssertTrue(Moments.list(from: nil, liveEdge: nil).isEmpty)
    for status in [LaunchStatus.scheduled, .holding, .scrubbed] {
      let file = LaunchFile(id: "launch-a", generatedAt: Fixture.liftoff, status: status, events: events)
      XCTAssertTrue(Moments.list(from: file, liveEdge: nil).isEmpty, "\(status)")
    }
  }

  func testStartAndLiftoffComeFirstThenEventsAlreadyReached() {
    let list = Moments.list(from: Fixture.lifted(writtenAfter: 400, events: events), liveEdge: nil)
    XCTAssertEqual(titles(list), ["Start", "Liftoff", "Max Q", "Hot-staging", "Booster Catch"])
    XCTAssertEqual(list.map(\.launchSeconds), [nil, 0, 58, 140, 389])
    XCTAssertEqual(list.map(\.id), ["start", "liftoff", "event-other-58", "event-stage-separation-140", "event-land-catch-389"])
  }

  func testLiftoffStartsTwentySecondsBeforeALandingAtItsOwnLeadAnyOtherTenAndStartGoesToZero() {
    let list = Moments.list(from: Fixture.lifted(writtenAfter: 400, events: events), liveEdge: nil)
    XCTAssertEqual(list[safe: 0]?.startPlace, .position(0))
    XCTAssertEqual(list[safe: 1]?.place, .date(Fixture.liftoff))
    XCTAssertEqual(list[safe: 1]?.startPlace, .date(Fixture.liftoff.addingTimeInterval(-20)))
    XCTAssertEqual(list[safe: 2]?.startPlace, .date(Fixture.liftoff.addingTimeInterval(48)))
    XCTAssertEqual(list[safe: 4]?.startPlace, .date(Fixture.liftoff.addingTimeInterval(359)))
  }

  func testAnUnconfirmedLandingNeverListsEvenLongAfterItsTimeAndAConfirmedOneDoes() {
    let late = Fixture.lifted(writtenAfter: 90000, events: events)
    let list = Moments.list(from: late, liveEdge: nil)
    XCTAssertEqual(titles(list), ["Start", "Liftoff", "Max Q", "Hot-staging", "Booster Catch"])
    let confirmed = events.dropLast() + [Fixture.event("Ship Catch", at: 81129, kind: .landCatch, confirmed: true)]
    XCTAssertEqual(
      titles(Moments.list(from: Fixture.lifted(writtenAfter: 90000, events: Array(confirmed)), liveEdge: nil)).last,
      "Ship Catch"
    )
  }

  func testAnotherKindListsOnlyOnceTheFileWasWrittenAfterItsTime() {
    let maxQ = [Fixture.event("Max Q", at: 58)]
    for (written, listed) in [(50.0, false), (58, false), (59, true), (60, true)] {
      let list = Moments.list(from: Fixture.lifted(writtenAfter: written, events: maxQ), liveEdge: nil)
      XCTAssertEqual(titles(list).contains("Max Q"), listed, "written at \(written)")
    }
  }

  func testNothingPastTheLiveEdgeListsEvenWhenConfirmed() {
    let file = Fixture.lifted(writtenAfter: 400, events: events)
    let behind = Moments.list(from: file, liveEdge: Fixture.liftoff.addingTimeInterval(150))
    XCTAssertEqual(titles(behind), ["Start", "Liftoff", "Max Q", "Hot-staging"])
    let beforeLiftoff = Moments.list(from: file, liveEdge: Fixture.liftoff.addingTimeInterval(-5))
    XCTAssertEqual(titles(beforeLiftoff), ["Start"])
    let exactly = Moments.list(from: file, liveEdge: Fixture.liftoff.addingTimeInterval(389))
    XCTAssertEqual(titles(exactly).last, "Booster Catch")
  }

  func testAMomentsFileListsItsOwnMomentsAsPlacesInTheVideo() throws {
    let data = Fixture.json([
      "schemaVersion": 1, "videoId": "talk-1",
      "moments": [["title": "Opening", "at": 0], ["title": "The Return", "at": 65]],
    ])
    let list = try Moments.list(from: MomentsFile.decode(data))
    XCTAssertEqual(titles(list), ["Opening", "The Return"])
    XCTAssertEqual(list.map(\.place), [.position(0), .position(65)])
    XCTAssertEqual(list.map(\.startPlace), [.position(0), .position(55)])
    XCTAssertEqual(list.map(\.launchSeconds), [nil, nil])
    XCTAssertEqual(list.map(\.kind), [.listed, .listed])
  }

  func testWatchingShowsFromWhereAMomentStartsToThirtyFiveSecondsAfterIt() {
    let list = Moments.list(from: Fixture.lifted(writtenAfter: 400, events: events), liveEdge: nil)
    func watching(_ seconds: Double) -> String? {
      Moments.watching(in: list, date: Fixture.liftoff.addingTimeInterval(seconds), position: 1000)
    }
    XCTAssertEqual(watching(48), "event-other-58")
    XCTAssertEqual(watching(58 + 35), "event-other-58")
    XCTAssertNil(watching(58 + 35.5))
    XCTAssertNil(watching(58 + 36))
    XCTAssertNil(watching(47.5))
    XCTAssertEqual(watching(-20), "liftoff")
    XCTAssertNil(watching(-20.5))
    XCTAssertEqual(watching(359), "event-land-catch-389")
  }

  func testWhenWindowsOverlapTheLatestMomentIsTheOneWatching() {
    let close = [Fixture.event("Max Q", at: 58), Fixture.event("Fairing", at: 70)]
    let list = Moments.list(from: Fixture.lifted(writtenAfter: 400, events: close), liveEdge: nil)
    func watching(_ seconds: Double) -> String? {
      Moments.watching(in: list, date: Fixture.liftoff.addingTimeInterval(seconds), position: 1000)
    }
    XCTAssertEqual(watching(55), "event-other-58")
    XCTAssertEqual(watching(80), "event-other-70")
    XCTAssertEqual(watching(100), "event-other-70")
  }

  func testStartIsWatchedForTheFirstThirtyFiveSecondsOfTheVideo() {
    let list = Moments.list(from: Fixture.lifted(writtenAfter: 400, events: events), liveEdge: nil)
    let before = Fixture.liftoff.addingTimeInterval(-3600)
    XCTAssertEqual(Moments.watching(in: list, date: before, position: 35), "start")
    XCTAssertNil(Moments.watching(in: list, date: before, position: 36))
    XCTAssertEqual(Moments.watching(in: list, date: nil, position: 3), "start")
  }

  func testAMomentsFileIsWatchedByPosition() throws {
    let data = Fixture.json([
      "schemaVersion": 1, "videoId": "talk-1",
      "moments": [["title": "Opening", "at": 0], ["title": "The Return", "at": 65]],
    ])
    let list = try Moments.list(from: MomentsFile.decode(data))
    XCTAssertEqual(Moments.watching(in: list, date: nil, position: 90), "moment-1")
    XCTAssertNil(Moments.watching(in: list, date: nil, position: 101))
  }

  func testFirstFocusGoesToTheLatestMomentPassedWhetherOrNotItIsBeingWatched() {
    let list = Moments.list(from: Fixture.lifted(writtenAfter: 400, events: events), liveEdge: nil)
    let date = Fixture.liftoff.addingTimeInterval(100)
    XCTAssertNil(Moments.watching(in: list, date: date, position: 1000))
    XCTAssertEqual(Moments.firstFocus(in: list, date: date, position: 1000), "event-other-58")
    XCTAssertEqual(Moments.firstFocus(in: list, date: Fixture.liftoff.addingTimeInterval(1000), position: 1000), "event-land-catch-389")
    XCTAssertEqual(Moments.firstFocus(in: list, date: Fixture.liftoff.addingTimeInterval(-60), position: 1000), "start")
    XCTAssertEqual(Moments.firstFocus(in: list, date: nil, position: 1000), "start")
    XCTAssertNil(Moments.firstFocus(in: [], date: date, position: 0))
  }

  func testFirstFocusGoesToTheMomentBeingWatchedEvenJustBeforeItComes() {
    let list = Moments.list(from: Fixture.lifted(writtenAfter: 400, events: events), liveEdge: nil)
    func at(_ seconds: Double) -> (watching: String?, focus: String?) {
      let date = Fixture.liftoff.addingTimeInterval(seconds)
      return (Moments.watching(in: list, date: date, position: 1000), Moments.firstFocus(in: list, date: date, position: 1000))
    }
    XCTAssertEqual(at(135).watching, "event-stage-separation-140")
    XCTAssertEqual(at(135).focus, "event-stage-separation-140")
  }

  func testAnIdDoesNotChangeWhenAnEarlierEventIsAdded() {
    let before = Moments.list(from: Fixture.lifted(writtenAfter: 400, events: events), liveEdge: nil)
    let earlier = [Fixture.event("Ignition", at: 3)] + events
    let after = Moments.list(from: Fixture.lifted(writtenAfter: 400, events: earlier), liveEdge: nil)
    let titleToID = { (list: [Moment]) in Dictionary(uniqueKeysWithValues: list.map { ($0.title, $0.id) }) }
    let (idsBefore, idsAfter) = (titleToID(before), titleToID(after))
    for (title, id) in idsBefore { XCTAssertEqual(idsAfter[title], id, title) }
    XCTAssertEqual(after.count, before.count + 1)
  }

  func testTwoEventsOfTheSameKindAtTheSameTimeGetDifferentIds() {
    let twins = [Fixture.event("Max Q", at: 58), Fixture.event("Max Q again", at: 58)]
    let list = Moments.list(from: Fixture.lifted(writtenAfter: 400, events: twins), liveEdge: nil)
    XCTAssertEqual(Set(list.map(\.id)).count, list.count)
    XCTAssertEqual(list.count, 4)
  }
}
