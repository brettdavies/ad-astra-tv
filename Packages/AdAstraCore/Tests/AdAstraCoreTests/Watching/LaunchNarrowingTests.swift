@testable import AdAstraCore
import XCTest

final class LaunchNarrowingTests: XCTestCase {
  private typealias Build = NarrowingBuilder

  private func ids(_ choice: LaunchChoice, filters: VideoFilters = VideoFilters()) -> [String] {
    Build.ids(Build.page(Build.fleet(), filters: filters, choice))
  }

  func testWithNoChoiceThePageIsTheVideoListCutToRecent() {
    let page = Build.page(Build.fleet())
    XCTAssertEqual(Build.ids(page), ["film", "s1", "f1", "n1", "nolaunch", "f2", "f3", "h1"])
    XCTAssertEqual(page.countLabel, "8 videos")
    XCTAssertEqual(page.choice, LaunchChoice())
    XCTAssertEqual(page.window, .recent)
    XCTAssertFalse(page.groupsByYear)
  }

  func testEachRocketListsItsLaunchBroadcastsOverAllYears() {
    XCTAssertEqual(ids(LaunchChoice(rocket: .falcon9)), ["f1", "f2", "f3", "old"])
    XCTAssertEqual(ids(LaunchChoice(rocket: .falconHeavy)), ["h1"])
    XCTAssertEqual(ids(LaunchChoice(rocket: .starship)), ["s1", "s2"])
  }

  func testEachSiteListsTheLaunchesSentThere() {
    XCTAssertEqual(ids(LaunchChoice(site: .droneShip)), ["f1", "old"])
    XCTAssertEqual(ids(LaunchChoice(site: .land)), ["f2", "h1"])
    XCTAssertEqual(ids(LaunchChoice(site: .tower)), ["s1"])
    XCTAssertEqual(ids(LaunchChoice(rocket: .falcon9, site: .land)), ["f2"])
  }

  func testARocketOrSitePageIsAllYearsWithNoRecentOnOffer() {
    let page = Build.page(Build.fleet(), LaunchChoice(rocket: .falcon9))
    XCTAssertEqual(page.window, .allYears)
    XCTAssertFalse(page.offersRecent)
    XCTAssertEqual(page.countLabel, "4 launches")
    XCTAssertTrue(page.groupsByYear)
  }

  func testTheMenusOfferOnlyWhatTheChosenRocketHasUsed() {
    let all = Build.page(Build.fleet())
    XCTAssertEqual(all.rockets, [.falcon9, .falconHeavy, .starship])
    XCTAssertEqual(all.sites, [.droneShip, .land, .tower])
    XCTAssertEqual(Build.page(Build.fleet(), LaunchChoice(rocket: .starship)).sites, [.tower])
    XCTAssertEqual(Build.page(Build.fleet(), LaunchChoice(rocket: .falcon9)).sites, [.droneShip, .land])
    XCTAssertEqual(Build.page(Build.fleet(), LaunchChoice(rocket: .falconHeavy)).sites, [.land])
  }

  func testNoPairTheMenusOfferGivesAnEmptyPage() {
    let start = Build.page(Build.fleet())
    var checked = 0
    defer { XCTAssertGreaterThan(checked, 20) }
    for rocket in [nil] + start.rockets.map(Optional.some) {
      let byRocket = Build.page(Build.fleet(), LaunchChoice(rocket: rocket))
      for site in [nil] + byRocket.sites.map(Optional.some) {
        let both = Build.page(Build.fleet(), LaunchChoice(rocket: rocket, site: site))
        let years: [YearOption?] = [nil] + both.years.map { YearOption.year($0) }
        for year in years {
          let page = Build.page(Build.fleet(), LaunchChoice(rocket: rocket, site: site, year: year))
          XCTAssertTrue(page.videos.contains { !$0.isLive }, "\(rocket as Any) \(site as Any) \(year as Any)")
          XCTAssertGreaterThan(page.count, 0)
          checked += 1
        }
      }
    }
  }

  func testDroneShipThenStarshipResetsTheSite() {
    var choice = LaunchChoice(site: .droneShip)
    XCTAssertEqual(Build.page(Build.fleet(), choice).choice.site, .droneShip)
    choice.rocket = .starship
    let page = Build.page(Build.fleet(), choice)
    XCTAssertNil(page.choice.site)
    XCTAssertEqual(page.choice.rocket, .starship)
    XCTAssertEqual(Build.ids(page), ["s1", "s2"])
    XCTAssertNil(Build.page(Build.fleet(), LaunchChoice(rocket: .falconHeavy, site: .droneShip)).choice.site)
  }

  func testALiveVideoStaysWhateverIsChosenAndOnlyAFittingOneIsCounted() {
    let live = Build.broadcast("live", "2026-12-23T17:00:00Z", state: .live)
    let liveStarship = Build.broadcast("live-s", "2026-12-23T16:00:00Z", launch: "L-live", state: .live)
    let withLive = Build.fleet(adding: [live, liveStarship], launches: [Build.launch("L-live", .starship, .tower)])
    XCTAssertEqual(Build.ids(Build.page(withLive)).prefix(2), ["live", "live-s"])
    let starship = Build.page(withLive, LaunchChoice(rocket: .starship))
    XCTAssertEqual(Build.ids(starship), ["live", "live-s", "s1", "s2"])
    XCTAssertEqual(starship.count, 3)
    XCTAssertEqual(Build.ids(Build.page(withLive, LaunchChoice(site: .land))).prefix(2), ["live", "live-s"])
  }

  func testAPostedVideoLeavesEvenOneWithALaunch() {
    XCTAssertFalse(ids(LaunchChoice(rocket: .falcon9)).contains("film"))
    XCTAssertFalse(ids(LaunchChoice(site: .droneShip)).contains("film"))
    XCTAssertTrue(ids(LaunchChoice()).contains("film"))
  }

  func testBroadcastsOffThenFalcon9StillListsLaunches() {
    let noBroadcasts = VideoFilters(showsBroadcasts: false)
    XCTAssertEqual(ids(LaunchChoice(rocket: .falcon9), filters: noBroadcasts), ["f1", "f2", "f3", "old"])
    XCTAssertEqual(ids(LaunchChoice(), filters: noBroadcasts), ["film"])
    let noVideos = VideoFilters(showsVideos: false)
    XCTAssertEqual(ids(LaunchChoice(rocket: .falcon9), filters: noVideos), ["f1", "f2", "f3", "old"])
  }

  func testALaunchWithoutAFieldAndABroadcastWithoutALaunchShowOnlyUnderAll() {
    for rocket in Rocket.allCases {
      XCTAssertFalse(ids(LaunchChoice(rocket: rocket)).contains("n1"))
      XCTAssertFalse(ids(LaunchChoice(rocket: rocket)).contains("nolaunch"))
    }
    XCTAssertTrue(ids(LaunchChoice()).contains("n1"))
    XCTAssertTrue(ids(LaunchChoice()).contains("nolaunch"))
  }

  func testAPlannedLaunchAloneOffersNothing() {
    let planned = LaunchEntry(
      id: "L-next", title: "Next", plannedLiftoffAt: Build.now.addingTimeInterval(86400), plannedPrecision: .minute,
      rocket: .falcon9, landingSite: .droneShip
    )
    let soon = Build.broadcast("soon", "2026-12-24T18:00:00Z", launch: "L-next", state: .upcoming)
    for videos in [[], [soon]] {
      let catalog = Build.catalog(videos, [planned])
      let page = Build.page(catalog, LaunchChoice(rocket: .falcon9))
      XCTAssertEqual(page.rockets, [])
      XCTAssertEqual(page.sites, [])
      XCTAssertNil(page.choice.rocket)
    }
  }

  func testTheNumberCountsDifferentLaunchesAndIsSingularForOne() {
    let replay = Build.broadcast("s1-replay", "2026-12-18T18:00:00Z", launch: "L-s1")
    let page = Build.page(Build.fleet(adding: [replay]), LaunchChoice(rocket: .starship))
    XCTAssertEqual(page.videos.count, 3)
    XCTAssertEqual(page.countLabel, "2 launches")
    XCTAssertEqual(Build.page(Build.fleet(), LaunchChoice(rocket: .falconHeavy)).countLabel, "1 launch")
    XCTAssertEqual(Build.page(Build.catalog([Build.fleetVideos[1]], Build.fleetLaunches)).countLabel, "1 video")
  }

  func testAHundredLaunchesGroupByYearAndAHundredAndOneByMonth() {
    func many(_ count: Int) -> Catalog {
      let launches = (0 ..< count).map { Build.launch("L\($0)", .falcon9, .droneShip) }
      let videos = (0 ..< count).map { day in
        let date = Build.now.addingTimeInterval(-Double(day) * 5 * 86400)
        return Video(
          id: "v\(day)", kind: .broadcast, title: "", description: "", date: date, state: .ended,
          streamURL: Build.stream, launchID: "L\(day)"
        )
      }
      return Build.catalog(videos, launches)
    }
    let hundred = Build.page(many(100), LaunchChoice(rocket: .falcon9))
    XCTAssertEqual(hundred.count, 100)
    XCTAssertTrue(hundred.groupsByYear)
    XCTAssertFalse(Build.page(many(101), LaunchChoice(rocket: .falcon9)).groupsByYear)
    XCTAssertFalse(Build.page(many(100), LaunchChoice(rocket: .falcon9, year: .year(2026))).groupsByYear)
    XCTAssertFalse(Build.page(many(100)).groupsByYear)
  }

  func testARefreshThatRemovesTheLastMatchGoesBackToAll() {
    let choice = LaunchChoice(rocket: .starship, site: .tower)
    let page = Build.page(Build.fleet(without: ["s1", "s2"]), choice)
    XCTAssertEqual(page.choice, LaunchChoice())
    XCTAssertEqual(page.window, .recent)
    XCTAssertEqual(Build.ids(page), ["film", "f1", "n1", "nolaunch", "f2", "f3", "h1"])
    let onlySite = Build.page(Build.fleet(without: ["s1"]), LaunchChoice(site: .tower))
    XCTAssertNil(onlySite.choice.site)
  }
}
