@testable import AdAstraCore
import XCTest

final class TogetherRulesTests: XCTestCase {
  private let liftoff = TogetherFixture.liftoff

  private func past(_ id: String, launchID: String? = "launch-a", live: Bool = false) -> Video {
    TogetherFixture.past(id, launchID: launchID, live: live)
  }

  func testAFinishedLaunchThatHasLiftedOffTakesPartAndGivesItsLiftoff() {
    XCTAssertEqual(TogetherRules.liftoff(of: past("a"), file: TogetherFixture.file()), liftoff)
  }

  func testTheExactLiftoffIsGivenWhenTheFileHasOneAndLiftoffAtWhenItHasNot() {
    let exact = liftoff.addingTimeInterval(0.4)
    XCTAssertEqual(TogetherRules.liftoff(of: past("a"), file: TogetherFixture.file(liftoffExactAt: exact)), exact)
    XCTAssertEqual(TogetherRules.liftoff(of: past("a"), file: TogetherFixture.file(liftoffExactAt: nil)), liftoff)
  }

  func testAnExactLiftoffDoesNotChangeWhoTakesPart() {
    let exact = liftoff.addingTimeInterval(0.4)
    XCTAssertNil(TogetherRules.liftoff(of: past("a", live: true), file: TogetherFixture.file(liftoffExactAt: exact)))
    XCTAssertNil(TogetherRules.liftoff(of: past("a", launchID: nil), file: TogetherFixture.file(liftoffExactAt: exact)))
    XCTAssertNil(TogetherRules.liftoff(of: past("a"), file: TogetherFixture.file(status: .scheduled, liftoffExactAt: exact)))
  }

  func testNothingTakesPartWithoutAFileThatSaysLiftedOffAndGivesTheTime() {
    XCTAssertNil(TogetherRules.liftoff(of: past("a"), file: nil))
    for status in [LaunchStatus.scheduled, .holding, .scrubbed] {
      XCTAssertNil(TogetherRules.liftoff(of: past("a"), file: TogetherFixture.file(status: status)), "\(status)")
    }
    XCTAssertNil(TogetherRules.liftoff(of: past("a"), file: TogetherFixture.file(liftoffAt: nil)))
  }

  func testALiveVideoOrOneWithoutALaunchNeverTakesPart() {
    XCTAssertNil(TogetherRules.liftoff(of: past("a", live: true), file: TogetherFixture.file()))
    XCTAssertNil(TogetherRules.liftoff(of: past("a", launchID: nil), file: TogetherFixture.file()))
  }

  func testTheButtonIsOfferedOnlyWithTwoOrMoreAndEveryOneTakingPart() {
    let file = TogetherFixture.file()
    let all: (Video) -> LaunchFile? = { _ in file }
    XCTAssertTrue(TogetherRules.isOffered(for: [past("a"), past("b")], file: all))
    XCTAssertTrue(TogetherRules.isOffered(for: (1 ... 4).map { past("p\($0)") }, file: all))
    XCTAssertFalse(TogetherRules.isOffered(for: [past("a")], file: all))
    XCTAssertFalse(TogetherRules.isOffered(for: [], file: all))
    XCTAssertFalse(TogetherRules.isOffered(for: [past("a"), past("b", live: true)], file: all))
    XCTAssertFalse(TogetherRules.isOffered(for: [past("a"), past("b", launchID: nil)], file: all))
    XCTAssertFalse(TogetherRules.isOffered(for: [past("a"), past("b")], file: { $0.id == "a" ? file : nil }))
  }

  func testAClockIsTheSecondsFromLiftoffAndAStartIsThirtyBefore() {
    XCTAssertEqual(TogetherRules.clock(of: liftoff.addingTimeInterval(392.5), liftoff: liftoff), 392.5)
    XCTAssertEqual(TogetherRules.clock(of: liftoff.addingTimeInterval(-30), liftoff: liftoff), -30)
    XCTAssertEqual(TogetherRules.startClock(leadIns: [2816, 2972]), -30)
    XCTAssertEqual(TogetherRules.startClock(leadIns: []), -30)
  }

  func testAStartIsNeverEarlierThanTheShortestLeadIn() {
    XCTAssertEqual(TogetherRules.startClock(leadIns: [2816, 20]), -20)
    XCTAssertEqual(TogetherRules.startClock(leadIns: [30, 31]), -30)
    XCTAssertEqual(TogetherRules.startClock(leadIns: [0]), 0)
  }

  func testTheStartPlaceCorrectsForWhereTheJumpLanded() {
    let target = liftoff.addingTimeInterval(-30)
    XCTAssertEqual(TogetherRules.startPlace(position: 2786.4, date: target.addingTimeInterval(0.4), target: target), 2786.0, accuracy: 1e-3)
    XCTAssertEqual(TogetherRules.startPlace(position: 2785.7, date: target.addingTimeInterval(-0.3), target: target), 2786.0, accuracy: 1e-3)
    XCTAssertEqual(TogetherRules.startPlace(position: 2786, date: target, target: target), 2786)
  }

  func testAPlaceAtOrPastTheEndIsPastButOneWithoutADurationIsNot() {
    XCTAssertTrue(TogetherRules.isPast(place: 7200, duration: 7200))
    XCTAssertTrue(TogetherRules.isPast(place: 7300, duration: 7200))
    XCTAssertFalse(TogetherRules.isPast(place: 7199, duration: 7200))
    XCTAssertFalse(TogetherRules.isPast(place: 9000, duration: nil))
  }

  func testTheRowHoldsPastLaunchesWithAnAddressNewestFirstWithoutThoseShowing() {
    let entry = { (id: String) in
      LaunchEntry(id: id, title: id, url: URL(string: "https://example.com/\(id).json"), isLiftoffSignedOff: true)
    }
    var old = past("old", launchID: "l-old")
    old.date = liftoff.addingTimeInterval(-9000)
    let noURL = past("noURL", launchID: "l-none")
    let catalog = Catalog(
      generatedAt: liftoff, refreshSeconds: 10,
      videos: [old, past("new", launchID: "l-new"), noURL, past("showing", launchID: "l-show"), past("plain", launchID: nil),
               past("airing", launchID: "l-air", live: true)],
      launches: [entry("l-old"), entry("l-new"), LaunchEntry(id: "l-none", title: "x"), entry("l-show"), entry("l-air")]
    )
    let row = TogetherRules.candidates(in: catalog, showing: ["showing"], now: liftoff)
    XCTAssertEqual(row.map(\.id), ["new", "old"])
  }

  func testTheRowStopsAtTwenty() {
    let videos = (1 ... 30).map { past("r\($0)", launchID: "l\($0)") }
    let launches = (1 ... 30).map {
      LaunchEntry(id: "l\($0)", title: "x", url: URL(string: "https://example.com/\($0).json"), isLiftoffSignedOff: true)
    }
    let catalog = Catalog(generatedAt: liftoff, refreshSeconds: 10, videos: videos, launches: launches)
    XCTAssertEqual(TogetherRules.candidates(in: catalog, showing: [], now: liftoff).count, 20)
  }

  func testALiftoffThatIsNotSignedOffIsNotOfferedYetStillGivesItsTime() {
    let signed = TogetherFixture.file()
    let unsigned = TogetherFixture.file(signed: false)
    let files = ["a": signed, "b": unsigned]
    XCTAssertTrue(TogetherRules.takesPart(past("a"), file: signed, mode: .launch))
    XCTAssertFalse(TogetherRules.takesPart(past("b"), file: unsigned, mode: .launch))
    XCTAssertFalse(TogetherRules.takesPart(past("a"), file: nil, mode: .launch))
    XCTAssertFalse(TogetherRules.takesPart(past("a", live: true), file: signed, mode: .launch))
    XCTAssertFalse(TogetherRules.isOffered(for: [past("a"), past("b")], file: { files[$0.id] }))
    XCTAssertTrue(TogetherRules.isOffered(for: [past("a"), past("c")], file: { _ in signed }))
    XCTAssertEqual(TogetherRules.zero(of: past("b"), file: unsigned, mode: .launch), liftoff)
    XCTAssertEqual(TogetherRules.liftoff(of: past("b"), file: unsigned), liftoff)
  }

  func testTheRowHoldsOnlyLaunchesWhoseLiftoffIsSignedOff() {
    let address = URL(string: "https://example.com/l.json")
    let launches = [
      LaunchEntry(id: "l-yes", title: "x", url: address, isLiftoffSignedOff: true),
      LaunchEntry(id: "l-no", title: "x", url: address),
    ]
    let videos = [past("yes", launchID: "l-yes"), past("no", launchID: "l-no")]
    let catalog = Catalog(generatedAt: liftoff, refreshSeconds: 10, videos: videos, launches: launches)
    XCTAssertEqual(TogetherRules.candidates(in: catalog, showing: [], now: liftoff).map(\.id), ["yes"])
  }
}
