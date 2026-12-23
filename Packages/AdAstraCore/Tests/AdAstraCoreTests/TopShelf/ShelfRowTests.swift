@testable import AdAstraCore
import XCTest

final class ShelfRowTests: XCTestCase {
  typealias Shelf = ShelfFixture

  private let next = Shelf.launch("next", at: "2026-12-23T20:02:00Z")

  private func coming() -> Video {
    Shelf.video("coming", minutesAgo: -600, launch: "next", state: .upcoming)
  }

  private func flown(_ count: Int) -> [Video] {
    (1 ... count).map { Shelf.video("r\($0)", minutesAgo: Double(1440 * $0), launch: "f\($0)") }
  }

  private func live(_ id: String, minutesAgo: Double, launch: String? = nil) -> Video {
    Shelf.video(id, live: true, minutesAgo: minutesAgo, launch: launch)
  }

  private func ids(_ catalog: Catalog) -> [String] {
    Shelf.items(catalog).map(\.identifier)
  }

  func testOneLiveThenTheNextLaunchThenThreeRecentLaunches() {
    let catalog = Shelf.catalog([live("now", minutesAgo: 5, launch: "f0"), coming()] + flown(4), launches: [next])
    let items = Shelf.items(catalog)
    XCTAssertEqual(items.map(\.identifier), ["live-now", "launch-next", "video-r1", "video-r2", "video-r3"])
    XCTAssertEqual(items.map(\.contextTitle).first, "Live Now")
    XCTAssertEqual(items[0].expiration, catalog.generatedAt.addingTimeInterval(600), "live items expire")
    XCTAssertEqual(items[1].expiration, Fixture.date("2026-12-23T20:02:00Z"), "the next launch expires at its time")
    XCTAssertNil(items[2].expiration, "recent launches stay when the live one ends")
  }

  func testTwoLiveThenTheNextLaunchThenTwoRecentLaunches() {
    let catalog = Shelf.catalog(
      [live("b", minutesAgo: 20), live("a", minutesAgo: 5), coming()] + flown(3), launches: [next]
    )
    XCTAssertEqual(ids(catalog), ["live-a", "live-b", "launch-next", "video-r1", "video-r2"])
  }

  func testSixLiveShowTheNewestFive() {
    let videos = (1 ... 6).map { live("l\($0)", minutesAgo: Double($0 * 10)) }
    let catalog = Shelf.catalog(videos.reversed() + flown(2), launches: [next])
    XCTAssertEqual(ids(catalog), ["live-l1", "live-l2", "live-l3", "live-l4", "live-l5"])
  }

  func testFiveLiveLeaveNoRoomForTheRest() {
    let videos = (1 ... 5).map { live("l\($0)", minutesAgo: Double($0 * 10)) }
    XCTAssertEqual(ids(Shelf.catalog(videos + flown(2), launches: [next])).count, 5)
    XCTAssertFalse(ids(Shelf.catalog(videos + flown(2), launches: [next])).contains("launch-next"))
  }

  func testNothingLiveShowsTheNextLaunchThenFourRecentLaunches() {
    let catalog = Shelf.catalog([coming()] + flown(6), launches: [next])
    XCTAssertEqual(ids(catalog), ["launch-next", "video-r1", "video-r2", "video-r3", "video-r4"])
  }

  func testWithNoNextLaunchFiveRecentLaunchesShow() {
    XCTAssertEqual(ids(Shelf.catalog(flown(7))), ["video-r1", "video-r2", "video-r3", "video-r4", "video-r5"])
  }

  func testOnlyPostedVideosShowTheFiveNewest() {
    let posted = (1 ... 6).map { Shelf.video("p\($0)", minutesAgo: Double(100 * $0), kind: .postedVideo) }
    XCTAssertEqual(ids(Shelf.catalog(posted)), ["video-p1", "video-p2", "video-p3", "video-p4", "video-p5"])
  }

  func testRecentLaunchesFillBeforePostedVideosAndOtherBroadcasts() {
    let posted = [Shelf.video("p1", minutesAgo: 10, kind: .postedVideo), Shelf.video("p2", minutesAgo: 20, kind: .postedVideo)]
    let plain = Shelf.video("plain", minutesAgo: 30)
    let catalog = Shelf.catalog(flown(2) + posted + [plain], launches: [next])
    XCTAssertEqual(ids(catalog), ["launch-next", "video-r1", "video-r2", "video-p1", "video-p2"])
  }

  func testAPostedVideoWithALaunchIdStillFillsOnlyAfterTheRecentLaunches() {
    let tagged = Shelf.video("tagged", minutesAgo: 5, kind: .postedVideo, launch: "f9")
    XCTAssertEqual(ids(Shelf.catalog([tagged] + flown(2))), ["video-r1", "video-r2", "video-tagged"])
  }

  func testTheLiveLaunchThatIsAlsoTheNextShowsOnlyAsLive() {
    let sooner = Shelf.launch("next", at: "2026-12-23T20:02:00Z")
    let later = Shelf.launch("later", at: "2026-12-30T20:00:00Z")
    let catalog = Shelf.catalog([live("now", minutesAgo: 5, launch: "next")] + flown(2), launches: [later, sooner])
    let items = Shelf.items(catalog)
    XCTAssertEqual(items.map(\.identifier), ["live-now", "launch-later", "video-r1", "video-r2"])
    XCTAssertEqual(items[1].contextTitle, "Next Launch, December 30, 2:00 PM")
    XCTAssertEqual(ids(Shelf.catalog([live("now", minutesAgo: 5, launch: "next")], launches: [sooner])), ["live-now"])
  }

  func testAFinishedBroadcastOfTheNextLaunchIsNotShownAgain() {
    let earlier = Shelf.video("earlier", minutesAgo: 30, launch: "next")
    let catalog = Shelf.catalog([earlier, coming()] + flown(4), launches: [next])
    XCTAssertEqual(ids(catalog), ["launch-next", "video-r1", "video-r2", "video-r3", "video-r4"])
  }

  func testNothingUnplayableFillsTheRow() {
    let catalog = Shelf.catalog(
      [
        Shelf.video("later", state: .upcoming), Shelf.video("nostream", stream: false),
        live("stale", minutesAgo: 5), Shelf.video("ok", minutesAgo: 600),
      ],
      generatedSecondsAgo: 700
    )
    XCTAssertEqual(ids(catalog), ["video-ok"])
  }

  func testFewerThanFiveShowWhatThereIs() {
    XCTAssertEqual(ids(Shelf.catalog(flown(2))), ["video-r1", "video-r2"])
    XCTAssertEqual(ids(Shelf.catalog(launches: [next])), ["launch-next"])
  }

  func testNoVideoShowsTwice() {
    let videos = [live("now", minutesAgo: 5, launch: "next")] + [coming()] + flown(6)
      + (1 ... 3).map { Shelf.video("p\($0)", minutesAgo: Double($0), kind: .postedVideo) }
    let items = Shelf.items(Shelf.catalog(videos, launches: [next, Shelf.launch("later", at: "2026-12-30T20:00:00Z")]))
    let shown = items.compactMap(\.moreInfoLink.pathComponents.last)
    XCTAssertEqual(Set(shown).count, shown.count)
    XCTAssertEqual(Set(items.map(\.identifier)).count, items.count)
  }

  func testTheRowIsTheSameWhateverTheOrderOfTheManifest() {
    let videos = [live("a", minutesAgo: 5), coming()] + flown(5)
    let forward = ids(Shelf.catalog(videos, launches: [next]))
    XCTAssertEqual(forward, ids(Shelf.catalog(videos.reversed(), launches: [next])))
    XCTAssertEqual(forward, ids(Shelf.catalog(videos.shuffled(), launches: [next])))
  }
}
