@testable import AdAstraCore
import XCTest

final class ShelfDetailsTests: XCTestCase {
  typealias Shelf = ShelfFixture

  private func card(_ identifier: String, in catalog: Catalog, offset: Double = 0) throws -> ShelfItem {
    try XCTUnwrap(Shelf.items(catalog, offset: offset).first { $0.identifier == identifier })
  }

  func testARecordingCarriesItsDescriptionItsDateAndItsLength() throws {
    let video = Shelf.video("v1", minutesAgo: 1440)
    let item = try card("video-v1", in: Shelf.catalog([video]))
    XCTAssertEqual(item.summary, "About v1.")
    XCTAssertEqual(item.creationDate, video.date)
    XCTAssertEqual(item.duration, 3600)
  }

  func testABroadcastThatIsLiveHasNoLengthEvenWhenTheCatalogGivesOne() throws {
    var live = Shelf.video("now", live: true)
    live.durationSeconds = 7200
    let item = try card("live-now", in: Shelf.catalog([live]))
    XCTAssertEqual(item.summary, "About now.")
    XCTAssertEqual(item.creationDate, live.date)
    XCTAssertNil(item.duration)
  }

  func testAMissingOrBlankDescriptionAndAMissingLengthStayEmpty() throws {
    var video = Shelf.video("v1")
    video.description = " \n\t "
    video.durationSeconds = nil
    var item = try card("video-v1", in: Shelf.catalog([video]))
    XCTAssertNil(item.summary)
    XCTAssertNil(item.duration)
    XCTAssertEqual(item.creationDate, video.date)

    video.description = ""
    video.durationSeconds = 0
    item = try card("video-v1", in: Shelf.catalog([video]))
    XCTAssertNil(item.summary)
    XCTAssertNil(item.duration)
  }

  func testADescriptionKeepsItsWordsAndLosesOnlyTheSpaceAroundThem() throws {
    var video = Shelf.video("v1")
    video.description = "  Stage one lands.\n"
    XCTAssertEqual(try card("video-v1", in: Shelf.catalog([video])).summary, "Stage one lands.")
  }

  func testAPostedVideoCarriesTheSameDetails() throws {
    let video = Shelf.video("clip", kind: .postedVideo)
    let item = try card("video-clip", in: Shelf.catalog([video]))
    XCTAssertEqual(item.summary, "About clip.")
    XCTAssertEqual(item.duration, 3600)
  }

  func testTheNextLaunchHasItsPlannedDateAndNoLength() throws {
    var broadcast = Shelf.video("up", minutesAgo: -120, launch: "next", state: .upcoming)
    broadcast.durationSeconds = 5400
    let catalog = Shelf.catalog([broadcast], launches: [Shelf.launch("next", at: "2026-12-23T20:02:00Z")])
    let item = try card("launch-next", in: catalog)
    XCTAssertEqual(item.creationDate, Fixture.date("2026-12-23T20:02:00Z"))
    XCTAssertEqual(item.summary, "Planned for December 23 at 2:02 PM\nAbout up.")
    XCTAssertNil(item.duration)
  }

  func testADayOnlyLaunchWithoutABroadcastHasNoSummary() throws {
    let catalog = Shelf.catalog(launches: [Shelf.launch("next", at: "2026-12-23T20:02:00Z", precision: .day)])
    let item = try card("launch-next", in: catalog)
    XCTAssertNil(item.summary)
    XCTAssertNil(item.duration)
  }

  func testAClockOffsetMovesTheExpiryButNotTheDateShown() throws {
    let catalog = Shelf.catalog(launches: [Shelf.launch("next", at: "2026-12-23T20:02:00Z")])
    let item = try card("launch-next", in: catalog, offset: -1200)
    XCTAssertEqual(item.expiration, Fixture.date("2026-12-23T20:22:00Z"))
    XCTAssertEqual(item.creationDate, Fixture.date("2026-12-23T20:02:00Z"))
  }

  func testLaunchTogetherNamesItsLaunchesAndHasNoDateOrLength() throws {
    let past = Shelf.past(2)
    let item = try card("together-b1-b2", in: Shelf.catalog(past.videos, launches: past.launches))
    XCTAssertEqual(item.summary, "The two most recent launches, Launch p1 from December 22 and Launch p2 from December 21.")
    XCTAssertNil(item.creationDate)
    XCTAssertNil(item.duration)
  }

  func testTwoShelvesDifferingOnlyInExpiryStillCompareEqualAndAChangedDetailDoesNot() throws {
    let video = Shelf.video("v1")
    var changed = video
    changed.description = "Another line."
    let base = try card("video-v1", in: Shelf.catalog([video]))
    let other = try card("video-v1", in: Shelf.catalog([changed]))
    XCTAssertEqual(base.withoutExpiry.summary, base.summary)
    XCTAssertEqual(base.withoutExpiry.creationDate, base.creationDate)
    XCTAssertEqual(base.withoutExpiry.duration, base.duration)
    XCTAssertNotEqual(base.withoutExpiry, other.withoutExpiry)
  }
}
