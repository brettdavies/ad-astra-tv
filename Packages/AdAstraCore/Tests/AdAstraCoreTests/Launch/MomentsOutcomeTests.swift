@testable import AdAstraCore
import XCTest

final class MomentsOutcomeTests: XCTestCase {
  private let tower = LaunchWords(usesTerms: true, landingSite: .tower)
  private let droneShip = LaunchWords(usesTerms: true, landingSite: .droneShip)

  private func catchEvent(_ title: String = "Booster Catch", outcome: EventOutcome?, confirmed: Bool = false) -> LaunchEvent {
    Fixture.event(title, at: 400, kind: .landCatch, confirmed: confirmed, before: 30, after: 20, outcome: outcome)
  }

  private func list(_ events: [LaunchEvent], words: LaunchWords = LaunchWords()) -> [Moment] {
    Moments.list(from: Fixture.lifted(writtenAfter: 5000, events: events), liveEdge: nil, words: words)
  }

  func testAnAbortedCatchListsAsCalledOffUnderTheSameIDAndKeepsItsPlannedName() throws {
    let moment = try XCTUnwrap(list([catchEvent(outcome: .aborted)])[safe: 2])
    XCTAssertEqual(moment.title, "Catch Called Off")
    XCTAssertEqual(moment.plannedTitle, "Booster Catch")
    XCTAssertEqual(moment.id, "event-land-catch-400")
    XCTAssertEqual(moment.kind, .event(.landCatch))
    XCTAssertEqual(moment.launchSeconds, 400)
    XCTAssertEqual(moment.clipBefore, 30)
    XCTAssertEqual(moment.clipAfter, 20)
  }

  func testALostBoosterOrShipListsUnderItsVehicle() {
    XCTAssertEqual(list([catchEvent(outcome: .lost)]).last?.title, "Booster Lost")
    XCTAssertEqual(list([catchEvent("Ship Catch", outcome: .lost)]).last?.title, "Ship Lost")
  }

  func testASplashdownWithEachOutcomeIsNamed() {
    let expected = [
      ("Booster Splashdown", EventOutcome.aborted, "Landing Called Off"), ("Ship Splashdown", .aborted, "Landing Called Off"),
      ("Booster Splashdown", .lost, "Booster Lost"), ("Ship Splashdown", .lost, "Ship Lost"),
    ]
    for (title, outcome, name) in expected {
      XCTAssertEqual(list([catchEvent(title, outcome: outcome)]).last?.title, name, "\(title) \(outcome)")
    }
  }

  func testTheTermsRenameTheMomentButThePlannedNameFollowsTheTableToo() throws {
    XCTAssertEqual(list([catchEvent(outcome: .aborted)], words: tower).last?.title, "Catch Abort")
    let lost = try XCTUnwrap(list([catchEvent("Booster Landing", outcome: .lost)], words: droneShip).last)
    XCTAssertEqual(lost.title, "Booster RUD")
    XCTAssertEqual(lost.plannedTitle, "ASDS Landing")
  }

  func testAConfirmedLandingListsUnderItsPlannedEventNameInTheChosenWords() throws {
    let landing = catchEvent("Booster Landing", outcome: nil, confirmed: true)
    XCTAssertEqual(list([landing]).last?.title, "Booster Landing")
    let moment = try XCTUnwrap(list([landing], words: droneShip).last)
    XCTAssertEqual(moment.title, "ASDS Landing")
    XCTAssertNil(moment.plannedTitle)
    XCTAssertEqual(list([Fixture.event("Ship Engine Cutoff", at: 489)], words: tower).last?.title, "SECO")
  }

  func testAnUnconfirmedLandingWithNoOutcomeStaysOut() {
    XCTAssertEqual(list([catchEvent(outcome: nil)]).map(\.title), ["Start", "Liftoff"])
  }

  func testAnOutcomeOnAnyOtherTitleListsNoMomentAndTheOtherEventsStay() {
    for title in ["Booster Touchdown", "Max Q", "booster catch", "Booster Catch 2"] {
      let events = [Fixture.event("Hot-staging", at: 140, kind: .stageSeparation), catchEvent(title, outcome: .lost)]
      XCTAssertEqual(list(events).map(\.title), ["Start", "Liftoff", "Hot-staging"], title)
    }
  }

  private func decoded(_ landing: [String: Any]) throws -> [Moment] {
    let events: [[String: Any]] = [
      ["kind": "other", "title": "Max Q", "at": 68], ["kind": "land-catch", "title": "Booster Catch", "at": 400].merging(landing) { $1 },
    ]
    let file = try LaunchFile.decode(Fixture.launchJSON(["events": events, "generatedAt": "2026-12-23T19:30:00Z"]))
    return Moments.list(from: file, liveEdge: nil)
  }

  func testAnUnknownOrWronglyTypedValueOrAnOutcomeBesideConfirmedListsNoLandingButKeepsTheRest() throws {
    for landing: [String: Any] in [
      ["outcome": "exploded"], ["outcome": 3], ["outcome": NSNull()], ["outcome": "lost", "confirmed": true],
      ["outcome": "aborted", "confirmed": true],
    ] {
      XCTAssertEqual(try decoded(landing).map(\.title), ["Start", "Liftoff", "Max Q"], "\(landing)")
    }
    XCTAssertEqual(try decoded(["outcome": "lost"]).map(\.title), ["Start", "Liftoff", "Max Q", "Booster Lost"])
  }

  func testAnOutcomeIsPlacedByItsOwnEventTimeAndStartsTenSecondsEarlier() throws {
    let file = Fixture.lifted(writtenAfter: 5000, events: [catchEvent(outcome: .lost)])
    let moment = try XCTUnwrap(Moments.list(from: file, liveEdge: nil).last)
    XCTAssertEqual(moment.place, .date(Fixture.liftoff.addingTimeInterval(400)))
    XCTAssertEqual(moment.startPlace, .date(Fixture.liftoff.addingTimeInterval(390)))
  }
}
