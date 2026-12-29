@testable import AdAstraCore
import XCTest

final class ShelfPicturesTests: XCTestCase {
  typealias Shelf = ShelfFixture

  private let losAngeles = NextFixture.calendar("America/Los_Angeles")
  private let auckland = NextFixture.calendar("Pacific/Auckland")

  private func titled(_ key: String) -> URL {
    Shelf.link("https://data.example.org/v1/shelf-pictures/\(key.replacing("/", with: "-")).jpg")
  }

  private func item(
    _ identifier: String, in catalog: Catalog, listing keys: [String], now: Date = Shelf.now, calendar: Calendar? = nil
  ) throws -> ShelfItem {
    var catalog = catalog
    catalog.shelf = Dictionary(uniqueKeysWithValues: keys.map { ($0, titled($0)) })
    let items = ShelfPlan.items(in: catalog, now: now, calendar: calendar ?? losAngeles)
    return try XCTUnwrap(items.first { $0.identifier == identifier })
  }

  func testALaunchsPictureIsOfItsDayWhereTheViewerIs() throws {
    let catalog = Shelf.catalog(launches: [Shelf.launch("next", at: "2026-12-30T01:20:00Z")])
    let keys = ["launch-next/12-29", "launch-next/12-30", "card/launch-next"]
    let here = try item("launch-next", in: catalog, listing: keys)
    XCTAssertEqual(here.fullImageURL, titled("launch-next/12-29"))
    XCTAssertEqual(here.cardImageURL, titled("card/launch-next"))
    XCTAssertEqual(
      try item("launch-next", in: catalog, listing: keys, calendar: auckland).fullImageURL, titled("launch-next/12-30")
    )
  }

  func testAVideosPictureNamesTheYearOnlyWhereThatYearIsOver() throws {
    var video = Shelf.video("v")
    video.date = Fixture.date("2026-12-26T06:00:00Z")
    let now = Fixture.date("2026-12-31T12:00:00Z")
    let keys = ["video-v/12-25", "video-v/2026-12-25", "video-v/12-26", "video-v/2026-12-26"]
    let picture = { try self.item("video-v", in: Shelf.catalog([video]), listing: keys, now: now, calendar: $0).fullImageURL }
    XCTAssertEqual(try picture(losAngeles), titled("video-v/12-25"))
    let shown = try item("video-v", in: Shelf.catalog([video]), listing: keys, now: now)
    XCTAssertEqual(shown.cardImageURL, video.images.wide, "a card never gets the full screen's picture")
    XCTAssertEqual(try picture(auckland), titled("video-v/2026-12-26"))
  }

  func testAnotherCalendarStillAsksForGregorianDigits() throws {
    var buddhist = Calendar(identifier: .buddhist)
    buddhist.timeZone = losAngeles.timeZone
    buddhist.locale = Locale(identifier: "th_TH@numbers=thai")
    var video = Shelf.video("v")
    video.date = Fixture.date("2025-12-26T20:00:00Z")
    let picture = try item("video-v", in: Shelf.catalog([video]), listing: ["video-v/2025-12-26"], calendar: buddhist)
    XCTAssertEqual(picture.fullImageURL, titled("video-v/2025-12-26"))
  }

  func testATitledPictureTakesTheLineAboutTheEarlierLaunchAwayAndAnotherDaysPictureDoesNot() throws {
    var past = Shelf.past(1)
    past.launches[0].rocket = .falcon9
    var next = Shelf.launch("next", at: "2026-12-30T01:20:00Z", precision: .day)
    next.rocket = .falcon9
    let catalog = Shelf.catalog(past.videos, launches: past.launches + [next])

    let titledItem = try item("launch-next", in: catalog, listing: ["launch-next/12-29"])
    XCTAssertEqual(titledItem.fullImageURL, titled("launch-next/12-29"))
    XCTAssertNil(titledItem.summary)
    XCTAssertNil(titledItem.cardImageURL, "a card never gets the full screen's picture")

    let plain = try item("launch-next", in: catalog, listing: ["launch-next/12-30", "launch-next/12-28"])
    XCTAssertEqual(plain.fullImageURL, Shelf.link("\(Shelf.root)/b1-wide.jpg"))
    XCTAssertEqual(plain.summary, "Pictured: Title b1, December 22")
  }

  func testEveryKindOfItemUsesOnlyItsOwnPictures() throws {
    let past = Shelf.past(2)
    let catalog = Shelf.catalog([Shelf.video("now", live: true)] + past.videos, launches: past.launches)
    let keys = ["together-b1-b2", "card/together-b1-b2", "live-now", "card/live-now"]
    for identifier in ["together-b1-b2", "live-now"] {
      let shown = try item(identifier, in: catalog, listing: keys)
      XCTAssertEqual(shown.fullImageURL, titled(identifier))
      XCTAssertEqual(shown.cardImageURL, titled("card/\(identifier)"))
    }
    XCTAssertEqual(try item("video-b1", in: catalog, listing: ["card/video-b1"]).cardImageURL, titled("card/video-b1"))
    let other = try item("together-b1-b2", in: catalog, listing: ["together-b2-b1", "together-b1-b3", "card/together-b2-b1"])
    XCTAssertEqual(other.fullImageURL, Shelf.link("\(Shelf.root)/b2-wide.jpg"))
    XCTAssertEqual(other.cardImageURL, Shelf.link("\(Shelf.root)/b2-wide.jpg"))
  }
}
