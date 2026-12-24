@testable import AdAstraCore
import XCTest

final class LaunchNarrowingRecentTests: XCTestCase {
  private typealias Build = NarrowingBuilder

  private let earlyJanuary = ManifestBuilder.date("2027-01-05T18:00:00Z")

  private func recent(_ dates: KeyValuePairs<String, String>, at time: Date = NarrowingBuilder.now, zone: String = "America/Chicago") -> [String] {
    let videos = dates.map { Build.broadcast($0.key, $0.value) }
    return Build.ids(Build.page(Build.catalog(videos, at: time), at: time, zone: zone))
  }

  func testTheCurrentYearHoldsMoreSoRecentIsTheWholeYear() {
    let list = recent([
      "e": "2025-12-30T18:00:00Z", "a": "2026-02-10T18:00:00Z", "b": "2026-03-05T18:00:00Z",
      "c": "2026-11-20T18:00:00Z", "d": "2026-12-20T18:00:00Z",
    ])
    XCTAssertEqual(list, ["d", "c", "b", "a"])
  }

  func testTheLastNinetyDaysHoldMoreInEarlyJanuary() {
    let list = recent(
      [
        "e": "2026-09-01T18:00:00Z", "d": "2026-10-10T18:00:00Z", "c": "2026-11-15T18:00:00Z",
        "b": "2026-12-20T18:00:00Z", "a": "2027-01-03T18:00:00Z",
      ], at: earlyJanuary
    )
    XCTAssertEqual(list, ["a", "b", "c", "d"])
  }

  func testFromAprilOnRecentStartsAtJanuaryFirstInTheViewersTimeZone() {
    let april = ManifestBuilder.date("2026-04-15T18:00:00Z")
    let list = recent(
      [
        "now": "2026-04-15T17:00:00Z", "jan": "2026-01-10T18:00:00Z", "first": "2026-01-01T06:00:00Z",
        "justBefore": "2026-01-01T05:59:59Z", "dec": "2025-12-20T18:00:00Z",
      ], at: april
    )
    XCTAssertEqual(list, ["now", "jan", "first"])
    XCTAssertEqual(recent(["first": "2026-01-01T06:00:00Z", "utc": "2026-01-01T00:30:00Z"], at: april, zone: "UTC"), ["first", "utc"])
  }

  func testFromJanuaryToMarchRecentStartsNinetyDaysBack() {
    let february = ManifestBuilder.date("2027-02-10T18:00:00Z")
    let list = recent(
      [
        "feb": "2027-02-01T18:00:00Z", "dec": "2026-12-15T18:00:00Z", "start": "2026-11-12T06:00:00Z",
        "justBefore": "2026-11-12T05:59:59Z", "oct": "2026-10-20T18:00:00Z",
      ], at: february
    )
    XCTAssertEqual(list, ["feb", "dec", "start"])
  }

  func testNeitherHoldingAnythingLeavesRecentOutAndShowsAllYears() {
    let page = Build.page(
      Build.catalog([Build.broadcast("x", "2025-03-01T18:00:00Z"), Build.broadcast("y", "2024-03-01T18:00:00Z")]),
      at: earlyJanuary
    )
    XCTAssertFalse(page.offersRecent)
    XCTAssertEqual(page.window, .allYears)
    XCTAssertEqual(Build.ids(page), ["x", "y"])
    XCTAssertEqual(page.years, [2025, 2024])
  }

  func testAVideoExactlyNinetyDaysOldIsInAndOneADayOlderIsOut() {
    let list = recent(
      [
        "a": "2027-01-03T18:00:00Z", "dec": "2026-12-20T18:00:00Z", "exact": "2026-10-07T17:00:00Z",
        "dayStart": "2026-10-07T05:00:00Z", "justBefore": "2026-10-07T04:59:59Z", "dayOlder": "2026-10-06T17:00:00Z",
      ], at: earlyJanuary
    )
    XCTAssertEqual(list, ["a", "dec", "exact", "dayStart"])
  }

  func testAVideoAtTheTurnOfTheYearIsInADifferentYearInEachTimeZone() {
    let turn = Build.broadcast("turn", "2027-01-01T04:00:00Z")
    let catalog = Build.catalog([turn, Build.broadcast("x", "2026-06-01T18:00:00Z"), Build.broadcast("y", "2027-05-01T18:00:00Z")])
    let august = ManifestBuilder.date("2027-08-01T18:00:00Z")
    func ids(_ year: Int, _ zone: String) -> [String] {
      Build.ids(Build.page(catalog, LaunchChoice(year: .year(year)), at: august, zone: zone))
    }
    XCTAssertEqual(ids(2026, "America/Chicago"), ["turn", "x"])
    XCTAssertEqual(ids(2026, "UTC"), ["x"])
    XCTAssertEqual(ids(2027, "America/Chicago"), ["y"])
    XCTAssertEqual(ids(2027, "UTC"), ["y", "turn"])
    XCTAssertEqual(Build.ids(Build.page(catalog, at: august, zone: "America/Chicago")), ["y"])
    XCTAssertEqual(Build.ids(Build.page(catalog, at: august, zone: "UTC")), ["y", "turn"])
  }

  func testTheFiltersWorkInsideTheWindowAndNeverMoveIt() {
    let now = ManifestBuilder.date("2027-01-20T18:00:00Z")
    let list = [
      Build.broadcast("a", "2027-01-05T18:00:00Z"), Build.broadcast("b", "2026-12-05T18:00:00Z"),
      Build.posted("p1", "2026-12-10T18:00:00Z"), Build.posted("p2", "2026-11-01T18:00:00Z"),
      Build.broadcast("old", "2026-10-01T18:00:00Z"),
    ]
    let catalog = Build.catalog(list, at: now)
    XCTAssertEqual(Build.ids(Build.page(catalog, at: now)), ["a", "p1", "b", "p2"])
    XCTAssertEqual(Build.ids(Build.page(catalog, filters: VideoFilters(showsVideos: false), at: now)), ["a", "b"])
    XCTAssertEqual(Build.ids(Build.page(catalog, filters: VideoFilters(showsBroadcasts: false), at: now)), ["p1", "p2"])
  }

  func testRecentEmptiedByAFilterShowsAllYears() {
    let videos = [Build.posted("p", "2026-12-20T18:00:00Z"), Build.broadcast("x", "2025-03-01T18:00:00Z")]
    let catalog = Build.catalog(videos)
    XCTAssertEqual(Build.ids(Build.page(catalog)), ["p"])
    let page = Build.page(catalog, filters: VideoFilters(showsVideos: false))
    XCTAssertFalse(page.offersRecent)
    XCTAssertEqual(page.window, .allYears)
    XCTAssertEqual(Build.ids(page), ["x"])
  }

  func testARocketShowsAllYearsAndClearingItReturnsToRecent() {
    let page = Build.page(Build.fleet(), LaunchChoice(rocket: .falcon9))
    XCTAssertEqual(page.window, .allYears)
    XCTAssertFalse(page.offersRecent)
    XCTAssertEqual(page.years, [2026, 2024])
    var withoutRocket = page.choice
    withoutRocket.rocket = nil
    let cleared = Build.page(Build.fleet(), withoutRocket)
    XCTAssertEqual(cleared.window, .recent)
    XCTAssertTrue(cleared.offersRecent)
  }

  func testAYearStaysWhileTheRocketChangesAndGoesBackWhenTheRocketHasNoLaunchThatYear() {
    var choice = LaunchChoice(year: .year(2026))
    XCTAssertEqual(Build.ids(Build.page(Build.fleet(), choice)), ["film", "s1", "f1", "n1", "nolaunch", "f2", "f3", "h1"])
    choice.rocket = .starship
    let starship = Build.page(Build.fleet(), choice)
    XCTAssertEqual(starship.choice.year, .year(2026))
    XCTAssertEqual(Build.ids(starship), ["s1"])
    XCTAssertEqual(Build.ids(Build.page(Build.fleet(), LaunchChoice(rocket: .starship, year: .year(2025)))), ["s2"])
    let none = Build.page(Build.fleet(), LaunchChoice(rocket: .starship, year: .year(2024)))
    XCTAssertNil(none.choice.year)
    XCTAssertEqual(none.window, .allYears)
    XCTAssertEqual(Build.ids(none), ["s1", "s2"])
  }

  func testAFilterThatTakesTheLastVideoOfTheYearGoesBackToRecent() {
    let catalog = Build.fleet(adding: [Build.posted("pv", "2023-03-01T18:00:00Z")])
    let choice = LaunchChoice(year: .year(2023))
    XCTAssertEqual(Build.ids(Build.page(catalog, choice)), ["pv"])
    let page = Build.page(catalog, filters: VideoFilters(showsVideos: false), choice)
    XCTAssertNil(page.choice.year)
    XCTAssertEqual(page.window, .recent)
    XCTAssertFalse(page.years.contains(2023))
  }

  func testARefreshThatTakesTheLastVideoOfTheYearGoesBackToRecent() {
    let page = Build.page(Build.fleet(without: ["old"]), LaunchChoice(year: .year(2024)))
    XCTAssertNil(page.choice.year)
    XCTAssertEqual(page.window, .recent)
  }

  func testALiveVideoStaysInRecentAndInAnOldYear() {
    let live = Build.broadcast("live", "2026-12-23T17:00:00Z", state: .live)
    let catalog = Build.fleet(adding: [live])
    XCTAssertEqual(Build.ids(Build.page(catalog)).first, "live")
    XCTAssertEqual(Build.ids(Build.page(catalog, LaunchChoice(year: .year(2024)))), ["live", "old"])
    XCTAssertEqual(Build.ids(Build.page(catalog, LaunchChoice(year: .allYears))).first, "live")
  }

  func testAllYearsStaysWithoutARocketAndCountsAsNoChoiceWithOne() {
    let plain = Build.page(Build.fleet(), LaunchChoice(year: .allYears))
    XCTAssertEqual(plain.choice.year, .allYears)
    XCTAssertEqual(plain.window, .allYears)
    XCTAssertEqual(plain.count, 10)
    XCTAssertNil(Build.page(Build.fleet(), LaunchChoice(rocket: .falcon9, year: .allYears)).choice.year)
    XCTAssertNil(Build.page(Build.fleet(), LaunchChoice(year: .recent)).choice.year)
  }

  func testYearsComeNewestFirstFromTheFinishedVideosOnThePage() {
    XCTAssertEqual(Build.page(Build.fleet()).years, [2026, 2025, 2024])
    XCTAssertEqual(Build.page(Build.fleet(), filters: VideoFilters(showsBroadcasts: false)).years, [2026])
    let live = Build.broadcast("live", "2020-01-01T18:00:00Z", state: .live)
    XCTAssertEqual(Build.page(Build.fleet(adding: [live])).years, [2026, 2025, 2024])
  }

  func testTheYearMenuNeedsMoreThanOneYearInTheWholeCatalog() {
    XCTAssertTrue(Build.page(Build.fleet()).showsYearMenu)
    let one = Build.catalog([Build.broadcast("a", "2026-01-01T18:00:00Z"), Build.broadcast("b", "2026-12-01T18:00:00Z")])
    XCTAssertFalse(Build.page(one).showsYearMenu)
    XCTAssertFalse(Build.page(Build.catalog([])).showsYearMenu)
    XCTAssertTrue(Build.page(Build.fleet(), filters: VideoFilters(showsBroadcasts: false)).showsYearMenu)
  }

  func testACatalogWithoutTheLaunchFieldsStillOffersItsYears() {
    let bare = Build.catalog(Build.fleetVideos, Build.fleetLaunches.map { Build.launch($0.id) })
    let page = Build.page(bare)
    XCTAssertEqual(page.years, [2026, 2025, 2024])
    XCTAssertTrue(page.showsYearMenu)
    XCTAssertEqual(page.rockets, [])
    XCTAssertEqual(page.sites, [])
    XCTAssertEqual(Build.ids(Build.page(bare, LaunchChoice(year: .year(2025)))), ["s2"])
  }

  func testTheHistoryArrivingGrowsThePageAndBringsTheYearMenu() {
    let now = ManifestBuilder.date("2027-02-10T18:00:00Z")
    let first = Build.catalog([Build.broadcast("r1", "2027-02-01T18:00:00Z"), Build.broadcast("r2", "2027-01-20T18:00:00Z")], at: now)
    let history = Build.catalog([Build.broadcast("h1", "2026-12-15T18:00:00Z"), Build.broadcast("h2", "2026-11-20T18:00:00Z")], at: now)
    let calendar = Build.calendar()
    let before = LaunchNarrowing.page(in: first, filters: VideoFilters(), choice: LaunchChoice(), now: now, calendar: calendar)
    let merged = CatalogMerge.merged(first, history)
    let after = LaunchNarrowing.page(in: merged, filters: VideoFilters(), choice: LaunchChoice(), now: now, calendar: calendar)
    XCTAssertEqual(Build.ids(before), ["r1", "r2"])
    XCTAssertEqual(Build.ids(after), ["r1", "r2", "h1", "h2"])
    XCTAssertEqual(before.years, [2027])
    XCTAssertEqual(after.years, [2027, 2026])
    XCTAssertFalse(before.showsYearMenu)
    XCTAssertTrue(after.showsYearMenu)
  }

  func testTheChoiceForALinkIsNoneInRecentAndTheVideosYearOtherwise() {
    let catalog = Build.fleet(adding: [Build.broadcast("live", "2026-12-23T17:00:00Z", state: .live)])
    let calendar = Build.calendar()
    func choice(_ id: String, _ filters: VideoFilters = VideoFilters()) -> LaunchChoice {
      let video = catalog.videos.first { $0.id == id }!
      return LaunchNarrowing.choice(showing: video, in: catalog, filters: filters, now: Build.now, calendar: calendar)
    }
    XCTAssertEqual(choice("f2"), LaunchChoice())
    XCTAssertEqual(choice("h1"), LaunchChoice())
    XCTAssertEqual(choice("live"), LaunchChoice())
    XCTAssertEqual(choice("s2"), LaunchChoice(year: .year(2025)))
    XCTAssertEqual(choice("old"), LaunchChoice(year: .year(2024)))
    XCTAssertEqual(choice("old", VideoFilters(showsBroadcasts: false)), LaunchChoice())
  }

  func testRecentIsNotOfferedWhenItHoldsOnlyALiveVideo() {
    let live = Build.broadcast("live", "2026-12-23T17:00:00Z", state: .live)
    let catalog = Build.catalog([live, Build.broadcast("a", "2024-05-01T18:00:00Z"), Build.broadcast("b", "2024-03-01T18:00:00Z")])
    let page = Build.page(catalog)
    XCTAssertFalse(page.offersRecent)
    XCTAssertEqual(page.window, .allYears)
    XCTAssertEqual(Build.ids(page), ["live", "a", "b"])
  }

  func testRecentIsOfferedWhenNothingIsFinishedAnywhere() {
    let live = Build.broadcast("live", "2026-12-23T17:00:00Z", state: .live)
    for videos in [[], [live]] {
      let page = Build.page(Build.catalog(videos))
      XCTAssertTrue(page.offersRecent, "\(videos.count) videos")
      XCTAssertEqual(page.window, .recent)
      XCTAssertEqual(Build.ids(page), videos.map(\.id))
    }
  }

  func testTheChoiceForALinkInEarlyJanuaryUsesTheNinetyDayWindow() {
    let videos = [
      Build.broadcast("jan", "2027-01-03T18:00:00Z"), Build.broadcast("dec", "2026-12-20T18:00:00Z"),
      Build.broadcast("oct", "2026-10-06T17:00:00Z"),
    ]
    let catalog = Build.catalog(videos, at: earlyJanuary)
    func choice(_ index: Int) -> LaunchChoice {
      LaunchNarrowing.choice(showing: videos[index], in: catalog, filters: VideoFilters(), now: earlyJanuary, calendar: Build.calendar())
    }
    XCTAssertEqual(choice(0), LaunchChoice())
    XCTAssertEqual(choice(1), LaunchChoice())
    XCTAssertEqual(choice(2), LaunchChoice(year: .year(2026)))
  }
}
