@testable import AdAstraCore
import XCTest

final class LandingRulesTests: XCTestCase {
  private let liftoff = TogetherFixture.liftoff

  private func event(
    _ title: String, at: Int = 420, confirmed: Bool = true, outcome: EventOutcome? = nil, kind: EventKind = .landCatch,
    exactAt: Date? = nil, signed: Bool = true
  ) -> LaunchEvent {
    LaunchEvent(
      kind: kind, title: title, at: at, isConfirmed: confirmed, outcome: outcome, exactAt: exactAt, isSignedOff: signed
    )
  }

  private func landing(_ events: [LaunchEvent], kind: LandingKind = .booster) -> String? {
    LandingRules.landing(of: TogetherFixture.past("a"), file: TogetherFixture.file(events: events), kind: kind)?.title
  }

  func testTheFirstConfirmedLandingOfEachKindCounts() {
    let events = [event("Booster Catch", at: 420), event("Ship Catch", at: 3400)]
    XCTAssertEqual(landing(events), "Booster Catch")
    XCTAssertEqual(landing(events, kind: .ship), "Ship Catch")
  }

  func testALandingThatWasCalledOffLostOrIsNotConfirmedNeverCounts() {
    let called = event("Booster Catch", confirmed: false, outcome: .aborted)
    let lost = event("Booster Landing", confirmed: false, outcome: .lost)
    let waiting = event("Booster Landing", confirmed: false)
    for bad in [called, lost, waiting] {
      XCTAssertNil(landing([bad]), "\(bad.title) \(String(describing: bad.outcome))")
      XCTAssertNil(landing([bad.withTitle("Ship Splashdown")], kind: .ship))
    }
  }

  func testAnUnconfirmedLandingIsSkippedForALaterConfirmedOneOfTheSameKind() {
    let events = [event("Booster Landing", at: 400, confirmed: false), event("Booster Catch", at: 500)]
    XCTAssertEqual(landing(events), "Booster Catch")
  }

  func testTheFirstOfTwoBoostersCounts() {
    let events = [event("Booster Splashdown", at: 400), event("Booster Catch", at: 500)]
    XCTAssertEqual(landing(events), "Booster Splashdown")
  }

  func testAnyOtherTitleOrKindOfEventNeverCounts() {
    let events = [
      event("Landing Burn"), event("Catch"), event("Falcon Booster Landing"), event("Booster Catch", kind: .other),
      event("Ship Catch", kind: .deploy), event("Stage Separation", kind: .stageSeparation),
    ]
    XCTAssertNil(landing(events))
    XCTAssertNil(landing(events, kind: .ship))
  }

  func testAVideoThatCannotTakePartHasNoLanding() {
    let file = TogetherFixture.file(events: [event("Booster Catch")])
    XCTAssertNil(LandingRules.landing(of: TogetherFixture.past("a", live: true), file: file, kind: .booster))
    XCTAssertNil(LandingRules.landing(of: TogetherFixture.past("a", launchID: nil), file: file, kind: .booster))
    XCTAssertNil(LandingRules.landing(of: TogetherFixture.past("a"), file: nil, kind: .booster))
    let scheduled = TogetherFixture.file(status: .scheduled, events: [event("Booster Catch")])
    XCTAssertNil(LandingRules.landing(of: TogetherFixture.past("a"), file: scheduled, kind: .booster))
    let noLiftoff = TogetherFixture.file(liftoffAt: nil, events: [event("Booster Catch")])
    XCTAssertNil(LandingRules.landing(of: TogetherFixture.past("a"), file: noLiftoff, kind: .booster))
  }

  func testTheInstantIsTheEventsExactTimeFirst() {
    let exact = liftoff.addingTimeInterval(421.37)
    let file = TogetherFixture.file(events: [event("Booster Catch", exactAt: exact)], liftoffExactAt: liftoff.addingTimeInterval(0.4))
    XCTAssertEqual(LandingRules.instant(of: TogetherFixture.past("a"), file: file, kind: .booster), exact)
  }

  func testWithoutAnExactTimeTheInstantIsTheExactLiftoffPlusTheEventsSeconds() {
    let file = TogetherFixture.file(events: [event("Booster Catch", at: 420)], liftoffExactAt: liftoff.addingTimeInterval(0.4))
    XCTAssertEqual(
      LandingRules.instant(of: TogetherFixture.past("a"), file: file, kind: .booster), liftoff.addingTimeInterval(420.4)
    )
  }

  func testWithoutAnyExactTimeTheInstantIsLiftoffPlusTheEventsSeconds() {
    let file = TogetherFixture.file(events: [event("Ship Catch", at: 3400)])
    XCTAssertEqual(
      LandingRules.instant(of: TogetherFixture.past("a"), file: file, kind: .ship), liftoff.addingTimeInterval(3400)
    )
    XCTAssertNil(LandingRules.instant(of: TogetherFixture.past("a"), file: file, kind: .booster))
  }

  func testAnExactEventTimeDoesNotLetAVideoThatCannotTakePartHaveAnInstant() {
    let exact = liftoff.addingTimeInterval(421)
    let file = TogetherFixture.file(events: [event("Booster Catch", exactAt: exact)])
    XCTAssertNil(LandingRules.instant(of: TogetherFixture.past("a", live: true), file: file, kind: .booster))
    XCTAssertNil(LandingRules.instant(of: TogetherFixture.past("a", launchID: nil), file: file, kind: .booster))
  }

  private func files(_ events: [String: [LaunchEvent]]) -> (Video) -> LaunchFile? {
    { video in events[video.id].map { TogetherFixture.file(events: $0) } }
  }

  func testTheKindIsBoostersWhenEveryPictureHasOne() {
    let both = [event("Booster Catch"), event("Ship Catch", at: 3400)]
    let videos = [TogetherFixture.past("a"), TogetherFixture.past("b")]
    XCTAssertEqual(LandingRules.kind(for: videos, file: files(["a": both, "b": [event("Booster Landing")]])), .booster)
    XCTAssertEqual(LandingRules.kind(for: videos, file: files(["a": both, "b": both])), .booster)
  }

  func testTheKindIsShipsWhenOnlySomePicturesHaveABoosterAndEveryOneHasAShip() {
    let both = [event("Booster Catch"), event("Ship Catch", at: 3400)]
    let shipOnly = [event("Booster Catch", confirmed: false, outcome: .aborted), event("Ship Splashdown", at: 3100)]
    let videos = [TogetherFixture.past("a"), TogetherFixture.past("b")]
    XCTAssertEqual(LandingRules.kind(for: videos, file: files(["a": both, "b": shipOnly])), .ship)
  }

  func testNoKindWhenNeitherFitsOrThereAreFewerThanTwoPictures() {
    let booster = [event("Booster Landing")]
    let ship = [event("Ship Catch", at: 3400)]
    let videos = [TogetherFixture.past("a"), TogetherFixture.past("b")]
    XCTAssertNil(LandingRules.kind(for: videos, file: files(["a": booster, "b": ship])))
    XCTAssertNil(LandingRules.kind(for: videos, file: files(["a": booster])))
    XCTAssertNil(LandingRules.kind(for: [TogetherFixture.past("a")], file: files(["a": booster])))
    XCTAssertNil(LandingRules.kind(for: [], file: files([:])))
  }

  func testACatalogEntryOffersAKindWhenAnyOfItsTitlesBelongsToIt() {
    let both = LaunchEntry(id: "a", title: "A", landings: ["Booster Catch", "Ship Catch"])
    let ship = LaunchEntry(id: "b", title: "B", landings: ["Ship Splashdown"])
    let other = LaunchEntry(id: "c", title: "C", landings: ["Landing"])
    let none = LaunchEntry(id: "d", title: "D")
    XCTAssertEqual([both, ship, other, none].map { LandingRules.offers($0, kind: .booster) }, [true, false, false, false])
    XCTAssertEqual([both, ship, other, none].map { LandingRules.offers($0, kind: .ship) }, [true, true, false, false])
  }

  func testALandingThatIsNotSignedOffIsNotOfferedBesideASignedLiftoffYetStillGivesItsInstant() {
    let file = TogetherFixture.file(events: [event("Booster Catch", signed: false)])
    let videos = [TogetherFixture.past("a"), TogetherFixture.past("b")]
    let mode = TogetherMode.land(.booster)
    XCTAssertEqual(TogetherRules.zero(of: videos[0], file: file, mode: mode), liftoff.addingTimeInterval(420))
    XCTAssertFalse(TogetherRules.takesPart(videos[0], file: file, mode: mode))
    XCTAssertFalse(TogetherRules.isOffered(for: videos, mode: mode, file: { _ in file }))
    XCTAssertNil(LandingRules.kind(for: videos, file: { _ in file }))
    XCTAssertTrue(TogetherRules.isOffered(for: videos, mode: .launch, file: { _ in file }))
    let signed = TogetherFixture.file(events: [event("Booster Catch")])
    XCTAssertTrue(TogetherRules.takesPart(videos[0], file: signed, mode: mode))
    XCTAssertFalse(TogetherRules.isOffered(for: videos, mode: mode, file: { $0.id == "a" ? signed : file }))
  }
}

private extension LaunchEvent {
  func withTitle(_ title: String) -> LaunchEvent {
    var copy = self
    copy.title = title
    return copy
  }
}
