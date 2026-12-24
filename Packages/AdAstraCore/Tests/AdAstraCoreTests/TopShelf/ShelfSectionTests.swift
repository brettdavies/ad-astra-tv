@testable import AdAstraCore
import XCTest

final class ShelfSectionTests: XCTestCase {
  typealias Shelf = ShelfFixture

  private let next = Shelf.launch("next", at: "2026-12-23T20:02:00Z")

  private func coming() -> Video {
    Shelf.video("coming", minutesAgo: -600, launch: "next", state: .upcoming)
  }

  private func live(_ id: String, minutesAgo: Double) -> Video {
    Shelf.video(id, live: true, minutesAgo: minutesAgo)
  }

  private func posted(_ count: Int) -> [Video] {
    (1 ... count).map { Shelf.video("clip\($0)", minutesAgo: Double(10 * $0), kind: .postedVideo) }
  }

  private func titles(_ catalog: Catalog) -> [String] {
    ShelfSection.grouping(Shelf.items(catalog)).map(\.title)
  }

  func testEverySectionShowsWhenThereIsSomethingForIt() {
    let past = Shelf.past(2)
    let catalog = Shelf.catalog(
      [live("now", minutesAgo: 5), coming()] + past.videos + posted(3), launches: [next] + past.launches
    )
    XCTAssertEqual(
      titles(catalog),
      ["Live Now", "Next Launch, December 23, 2:02 PM", "Launch Together", "Recent Launches", "Recent Videos"]
    )
  }

  func testWithNothingLiveThereIsNoLiveNowSection() {
    let past = Shelf.past(3)
    let catalog = Shelf.catalog([coming()] + past.videos, launches: [next] + past.launches)
    XCTAssertEqual(
      titles(catalog), ["Next Launch, December 23, 2:02 PM", "Launch Together", "Recent Launches"]
    )
  }

  func testWithNoNextLaunchThereIsNoNextLaunchSection() {
    let past = Shelf.past(3)
    let catalog = Shelf.catalog([live("now", minutesAgo: 5)] + past.videos, launches: past.launches)
    XCTAssertEqual(titles(catalog), ["Live Now", "Launch Together", "Recent Launches"])
  }

  func testAnEmptyListHasNoSections() {
    XCTAssertEqual(titles(Shelf.catalog()), [])
  }

  func testRecentLaunchesAndRecentVideosAreApart() {
    let launchesOnly = Shelf.past(2).videos
    let items = Shelf.items(Shelf.catalog(launchesOnly + posted(2)))
    XCTAssertEqual(items.map(\.identifier), ["video-b1", "video-b2", "video-clip1", "video-clip2"])
    XCTAssertEqual(items.map(\.section), ["Recent Launches", "Recent Launches", "Recent Videos", "Recent Videos"])
  }

  func testTheNextLaunchsDateIsInItsSectionTitleWithATimeOrWithOnlyADay() {
    let timed = Shelf.items(Shelf.catalog(launches: [next]))
    XCTAssertEqual(timed.map(\.section), ["Next Launch, December 23, 2:02 PM"])
    XCTAssertEqual(timed[0].title, "Launch next", "the title is the launch's, whole")
    let day = Shelf.launch("day", at: "2026-12-28T01:48:00Z", precision: .day)
    let sections = Shelf.items(Shelf.catalog(launches: [day]), calendar: NextFixture.calendar("America/Chicago")).map(\.section)
    XCTAssertEqual(sections, ["Next Launch, December 27"])
  }

  func testSelectPlaysALiveAndARecentCardAndOpensTheCountdownOnTheNextLaunch() {
    let catalog = Shelf.catalog([live("now", minutesAgo: 5)] + Shelf.past(1).videos, launches: [next])
    let items = Shelf.items(catalog)
    XCTAssertEqual(items.map(\.identifier), ["live-now", "launch-next", "video-b1"])
    XCTAssertEqual(items[0].selectLink, Shelf.link("adastratv://play/now"))
    XCTAssertEqual(items[2].selectLink, Shelf.link("adastratv://play/b1"))
    XCTAssertEqual(items[1].selectLink, Shelf.link("adastratv://countdown/next"))
    XCTAssertNil(items[1].playLink, "Play/Pause does nothing on the next launch")
    XCTAssertEqual(items[2].moreInfoLink, Shelf.link("adastratv://video/b1"), "the Gallery link stays for videos")
  }

  func testARecentCardKeepsItsDateInTheContextLine() {
    let items = Shelf.items(Shelf.catalog(Shelf.past(1).videos))
    XCTAssertEqual(items.map(\.contextTitle), ["December 22"])
  }

  func testGroupingKeepsTheOrderAndSplitsOnlyWhereTheTitleChanges() {
    func item(_ id: String, _ section: String) -> ShelfItem {
      ShelfItem(
        identifier: id, section: section, contextTitle: "", title: id, imageURL: nil, expiration: nil, playLink: nil,
        moreInfoLink: Shelf.link("adastratv://video/\(id)")
      )
    }
    let items = [item("a", "One"), item("b", "One"), item("c", "Two"), item("d", "One")]
    let sections = ShelfSection.grouping(items)
    XCTAssertEqual(sections.map(\.title), ["One", "Two", "One"])
    XCTAssertEqual(sections.map { $0.items.map(\.identifier) }, [["a", "b"], ["c"], ["d"]])
    XCTAssertEqual(ShelfSection.grouping([]), [])
    XCTAssertFalse(sections.contains { $0.items.isEmpty })
  }
}
