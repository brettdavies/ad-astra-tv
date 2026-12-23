@testable import AdAstraCore
import XCTest

final class ShelfPlanTests: XCTestCase {
  typealias Shelf = ShelfFixture

  func testAnEmptyCatalogGivesNothing() {
    XCTAssertEqual(Shelf.items(Shelf.catalog()), [])
  }

  func testWithNothingLiveAndNoLaunchTheFiveNewestShow() {
    let videos = (1 ... 7).map { Shelf.video("v\($0)", minutesAgo: Double(60 * 24 * $0)) }
    let items = Shelf.items(Shelf.catalog(videos.reversed()))
    XCTAssertEqual(items.map(\.identifier), ["video-v1", "video-v2", "video-v3", "video-v4", "video-v5"])
    XCTAssertEqual(items.map(\.contextTitle), ["December 22", "December 21", "December 20", "December 19", "December 18"])
    XCTAssertEqual(items[0].title, "Title v1")
    XCTAssertEqual(items[0].imageURL, Shelf.link("\(Shelf.root)/v1-wide.jpg"))
    XCTAssertEqual(items[0].playLink, Shelf.link("adastratv://play/v1"))
    XCTAssertEqual(items[0].moreInfoLink, Shelf.link("adastratv://video/v1"))
    XCTAssertNil(items[0].expiration, "a recording does not expire")
  }

  func testALaunchItemHasMoreInfoOnlyAndExpiresAtItsPlannedTime() throws {
    let catalog = Shelf.catalog(launches: [Shelf.launch("next", at: "2026-12-23T20:02:00Z")])
    let launch = try XCTUnwrap(Shelf.items(catalog).first)
    XCTAssertEqual(launch.contextTitle, "Next Launch, December 23, 2:02 PM")
    XCTAssertEqual(launch.title, "Launch next")
    XCTAssertEqual(launch.moreInfoLink, Shelf.link("adastratv://countdown/next"))
    XCTAssertNil(launch.playLink, "a launch has More Info only")
    XCTAssertEqual(launch.expiration, Fixture.date("2026-12-23T20:02:00Z"))
  }

  func testTitlesAreCutToTheContractsLength() {
    let long = String(repeating: "T", count: 5000)
    let catalog = Shelf.catalog(
      [Shelf.video("a", title: long), Shelf.video("b", live: true, title: long)],
      launches: [LaunchEntry(id: "next", title: long, plannedLiftoffAt: Fixture.date("2026-12-24T20:00:00Z"), plannedPrecision: .minute)]
    )
    let items = Shelf.items(catalog)
    XCTAssertEqual(items.count, 3)
    XCTAssertEqual(items.map(\.title.count), [ShelfPlan.titleLimit, ShelfPlan.titleLimit, ShelfPlan.titleLimit])
  }

  func testALaunchMoreThanAYearAheadIsIgnored() {
    let near = Shelf.launch("near", at: "2027-12-22T20:00:00Z")
    let far = Shelf.launch("far", at: "2027-12-25T20:00:00Z")
    let typo = Shelf.launch("typo", at: "9999-12-31T23:59:59Z")
    XCTAssertEqual(Shelf.items(Shelf.catalog(launches: [typo, far, near])).map(\.identifier), ["launch-near"])
    XCTAssertEqual(Shelf.items(Shelf.catalog(launches: [typo, far])), [])
  }

  func testNoWordOnTheShelfEverSaysTodayOrCountsDown() {
    let catalog = Shelf.catalog(
      [Shelf.video("a", minutesAgo: 5)], launches: [Shelf.launch("next", at: "2026-12-23T19:00:00Z")]
    )
    for item in Shelf.items(catalog) {
      XCTAssertFalse(item.contextTitle.lowercased().contains("today"), item.contextTitle)
      XCTAssertFalse(item.contextTitle.lowercased().contains("liftoff"), item.contextTitle)
    }
  }

  func testTheEarliestLaunchAheadIsChosenAndOneWithoutATimeIsIgnored() {
    let catalog = Shelf.catalog(launches: [
      Shelf.launch("late", at: "2026-12-30T20:00:00Z"), Shelf.launch("none", at: nil),
      Shelf.launch("past", at: "2026-12-23T12:00:00Z"), Shelf.launch("soon", at: "2026-12-24T20:00:00Z"),
    ])
    XCTAssertEqual(Shelf.items(catalog).map(\.identifier), ["launch-soon"])
  }

  func testALaunchTakesTheLatestBroadcastsWidePicture() {
    let catalog = Shelf.catalog(
      [
        Shelf.video("old", minutesAgo: 900, launch: "next"),
        Shelf.video("coming", minutesAgo: -600, launch: "next", state: .upcoming),
        Shelf.video("other", launch: "else"),
      ],
      launches: [Shelf.launch("next", at: "2026-12-23T20:02:00Z")]
    )
    XCTAssertEqual(Shelf.items(catalog)[0].imageURL, Shelf.link("\(Shelf.root)/coming-wide.jpg"))
  }

  func testAVideoWithoutPicturesStillShowsWithNone() {
    let items = Shelf.items(Shelf.catalog([Shelf.video("a", pictures: false)]))
    XCTAssertEqual(items.map(\.identifier), ["video-a"])
    XCTAssertNil(items[0].imageURL)
  }

  func testAPostedVideoShowsAsARecording() {
    let items = Shelf.items(Shelf.catalog([Shelf.video("clip", minutesAgo: 10, kind: .postedVideo)]))
    XCTAssertEqual(items.map(\.identifier), ["video-clip"])
    XCTAssertEqual(items[0].playLink, Shelf.link("adastratv://play/clip"))
  }

  func testAnIdentifierIsUniqueEvenWhenALaunchAndAVideoShareAnId() {
    let catalog = Shelf.catalog([Shelf.video("a")], launches: [Shelf.launch("a", at: "2026-12-24T20:00:00Z")])
    let identifiers = Shelf.items(catalog).map(\.identifier)
    XCTAssertEqual(identifiers, ["launch-a", "video-a"])
    XCTAssertEqual(Set(identifiers).count, identifiers.count)
  }

  func testLinkSchemeIsTheAppsOwn() {
    XCTAssertEqual(ShelfPlan.linkScheme, "adastratv")
  }
}
