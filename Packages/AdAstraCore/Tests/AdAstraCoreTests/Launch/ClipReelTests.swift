@testable import AdAstraCore
import XCTest

final class ClipReelTests: XCTestCase {
  private func reel(_ file: LaunchFile, liveEdge: Date? = nil, words: LaunchWords = LaunchWords()) -> ClipReel {
    ClipReel(moments: Moments.list(from: file, liveEdge: liveEdge, words: words), liveEdge: liveEdge)
  }

  func testLiftoffAndSeparationMakeTwoParts() {
    let file = Fixture.lifted(writtenAfter: 400, events: [Fixture.event("Hot-staging", at: 140, kind: .stageSeparation)])
    let reel = reel(file)
    XCTAssertEqual(reel.parts.map(\.title), ["Liftoff", "Hot-staging"])
    XCTAssertTrue(reel.isOffered)
    XCTAssertEqual(reel.parts[safe: 0]?.start, Fixture.liftoff.addingTimeInterval(-20))
    XCTAssertEqual(reel.parts[safe: 0]?.end, Fixture.liftoff.addingTimeInterval(35))
    XCTAssertEqual(reel.parts[safe: 0]?.length, 55)
  }

  func testLiftoffAloneIsNotOffered() {
    let reel = reel(Fixture.lifted(writtenAfter: 400))
    XCTAssertEqual(reel.parts.map(\.title), ["Liftoff"])
    XCTAssertFalse(reel.isOffered)
  }

  func testAnUnconfirmedLandingMakesNoPartAndAConfirmedOneUsesItsOwnClipTimes() {
    let unconfirmed = Fixture.event("Booster Catch", at: 389, kind: .landCatch)
    let sep = Fixture.event("Hot-staging", at: 140, kind: .stageSeparation)
    XCTAssertEqual(reel(Fixture.lifted(writtenAfter: 9000, events: [sep, unconfirmed])).parts.count, 2)
    let confirmed = Fixture.event("Booster Catch", at: 389, kind: .landCatch, confirmed: true, before: 30, after: 20)
    let parts = reel(Fixture.lifted(writtenAfter: 9000, events: [sep, confirmed])).parts
    XCTAssertEqual(parts.map(\.title), ["Liftoff", "Hot-staging", "Booster Catch"])
    XCTAssertEqual(parts[safe: 2]?.start, Fixture.liftoff.addingTimeInterval(359))
    XCTAssertEqual(parts[safe: 2]?.end, Fixture.liftoff.addingTimeInterval(409))
  }

  func testACalledOffCatchAndALostShipMakePartsUnderTheirPlannedNamesWithTheirOwnClipTimes() {
    let events = [
      Fixture.event("Hot-staging", at: 140, kind: .stageSeparation),
      Fixture.event("Booster Catch", at: 400, kind: .landCatch, before: 30, after: 20, outcome: .aborted),
      Fixture.event("Ship Catch", at: 3600, kind: .landCatch, before: 30, outcome: .lost),
    ]
    let parts = reel(Fixture.lifted(writtenAfter: 9000, events: events)).parts
    XCTAssertEqual(parts.map(\.title), ["Liftoff", "Hot-staging", "Booster Catch", "Ship Catch"])
    XCTAssertEqual(parts[safe: 2]?.start, Fixture.liftoff.addingTimeInterval(370))
    XCTAssertEqual(parts[safe: 2]?.end, Fixture.liftoff.addingTimeInterval(420))
    XCTAssertEqual(parts[safe: 3]?.start, Fixture.liftoff.addingTimeInterval(3570))
    XCTAssertEqual(parts[safe: 3]?.end, Fixture.liftoff.addingTimeInterval(3635))
  }

  func testAPartNeverNamesAnOutcomeWhateverTheTerms() {
    let lost = Fixture.event("Booster Landing", at: 503, kind: .landCatch, outcome: .lost)
    let file = Fixture.lifted(writtenAfter: 9000, events: [lost])
    XCTAssertEqual(reel(file).parts.map(\.title), ["Liftoff", "Booster Landing"])
    for (site, name) in [(LandingSite.droneShip, "ASDS Landing"), (.land, "RTLS Landing"), (.tower, "Booster Landing")] {
      let words = LaunchWords(usesTerms: true, landingSite: site)
      XCTAssertEqual(reel(file, words: words).parts.map(\.title), ["Liftoff", name])
    }
  }

  func testAnOutcomeOnAnUnnamedTitleMakesNoPart() {
    let events = [Fixture.event("Booster Touchdown", at: 400, kind: .landCatch, outcome: .lost)]
    XCTAssertEqual(reel(Fixture.lifted(writtenAfter: 9000, events: events)).parts.map(\.title), ["Liftoff"])
  }

  func testCatchUpIncludesAnOutcomePartOnceItIsFullyPastTheLiveEdge() {
    let events = [Fixture.event("Ship Catch", at: 400, kind: .landCatch, before: 30, outcome: .lost)]
    let file = Fixture.lifted(writtenAfter: 9000, events: events)
    let moments = { (edge: Double) in
      Moments.list(
        from: file, isLive: true, liveEdge: Fixture.liftoff.addingTimeInterval(edge),
        reached: Fixture.liftoff.addingTimeInterval(edge)
      )
    }
    XCTAssertEqual(ClipReel(moments: moments(434), liveEdge: Fixture.liftoff.addingTimeInterval(434)).parts.count, 1)
    XCTAssertEqual(ClipReel(moments: moments(435), liveEdge: Fixture.liftoff.addingTimeInterval(435)).parts.count, 2)
  }

  func testOtherEventsAreListedAsMomentsButNeverAreParts() {
    let file = Fixture.lifted(writtenAfter: 400, events: [Fixture.event("Max Q", at: 58)])
    XCTAssertTrue(Moments.list(from: file, liveEdge: nil).map(\.title).contains("Max Q"))
    XCTAssertEqual(reel(file).parts.map(\.title), ["Liftoff"])
  }

  func testPartsFollowTheOrderOfTheFlightWhateverOrderTheFileListsThemAndDeployUsesItsClipAfter() throws {
    let events: [[String: Any]] = [
      ["kind": "deploy", "title": "Deploy", "at": 2087, "clipAfter": 60],
      ["kind": "stage-separation", "title": "Hot-staging", "at": 140],
    ]
    let file = try LaunchFile.decode(Fixture.launchJSON(["events": events]))
    let parts = reel(file).parts
    XCTAssertEqual(parts.map(\.title), ["Liftoff", "Hot-staging", "Deploy"])
    XCTAssertEqual(parts[safe: 2]?.end, Fixture.date("2026-12-23T19:00:00Z").addingTimeInterval(2147))
  }

  func testOnLiveVideoAPartCountsOnceItIsFullyPast() {
    let file = Fixture.lifted(writtenAfter: 400, events: [Fixture.event("Hot-staging", at: 140, kind: .stageSeparation)])
    let almost = reel(file, liveEdge: Fixture.liftoff.addingTimeInterval(174.9))
    XCTAssertEqual(almost.parts.map(\.title), ["Liftoff"])
    XCTAssertFalse(almost.isOffered)
    let done = reel(file, liveEdge: Fixture.liftoff.addingTimeInterval(175))
    XCTAssertEqual(done.parts.map(\.title), ["Liftoff", "Hot-staging"])
    XCTAssertTrue(done.isOffered)
    XCTAssertTrue(reel(file, liveEdge: Fixture.liftoff.addingTimeInterval(34.9)).parts.isEmpty)
  }

  func testTheLengthAddsPartsThatDiffer() {
    let separation = Fixture.event("Hot-staging", at: 140, kind: .stageSeparation)
    let catchOne = Fixture.event("Booster Catch", at: 389, kind: .landCatch, confirmed: true, before: 30, after: 20)
    let reel = reel(Fixture.lifted(writtenAfter: 9000, events: [separation, catchOne]))
    XCTAssertEqual(reel.parts.map(\.length), [55, 45, 50])
    XCTAssertEqual(reel.length, 150)
    XCTAssertEqual(reel.minutes, 3)
  }

  func testMinutesRoundAndNeverFallBelowOne() {
    let part = { (id: String, seconds: Int) in
      Moment(
        id: id, title: id, kind: .liftoff, launchSeconds: 0, place: .date(Fixture.liftoff),
        startPlace: .date(Fixture.liftoff), clipBefore: 0, clipAfter: seconds
      )
    }
    XCTAssertEqual(ClipReel(moments: [part("a", 4), part("b", 6)], liveEdge: nil).minutes, 1)
    XCTAssertEqual(ClipReel(moments: [part("a", 60), part("b", 29)], liveEdge: nil).minutes, 1)
    XCTAssertEqual(ClipReel(moments: [part("a", 60), part("b", 30)], liveEdge: nil).minutes, 2)
  }

  func testAPartThatStartsAfterTheRecordingsEndIsLeftOutAndOneThatRunsOverItStays() {
    let events = [
      Fixture.event("Hot-staging", at: 140, kind: .stageSeparation),
      Fixture.event("Payload Deploy", at: 3600, kind: .deploy),
    ]
    let file = Fixture.lifted(writtenAfter: 9000, events: events)
    let moments = Moments.list(from: file, liveEdge: nil, words: LaunchWords())
    let reel = ClipReel(moments: moments, liveEdge: nil, recordingEnd: Fixture.liftoff.addingTimeInterval(150))
    XCTAssertEqual(reel.parts.map(\.title), ["Liftoff", "Hot-staging"])
  }
}
