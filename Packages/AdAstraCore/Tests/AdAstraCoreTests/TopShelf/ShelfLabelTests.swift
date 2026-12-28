@testable import AdAstraCore
import XCTest

final class ShelfLabelTests: XCTestCase {
  typealias Shelf = ShelfFixture

  private let evening = "2026-12-24T01:20:00Z"

  private func item(_ identifier: String, _ videos: [Video] = [], launches: [LaunchEntry] = []) throws -> ShelfItem {
    try XCTUnwrap(Shelf.items(Shelf.catalog(videos, launches: launches)).first { $0.identifier == identifier })
  }

  func testEveryKindOfItemSaysWhatItIsAndWhen() throws {
    let live = Shelf.video("now", live: true, title: "Starlink 15-19")
    XCTAssertEqual(try item("live-now", [live]).label, "Live Now, Starlink 15-19")
    XCTAssertEqual(
      try item("launch-next", launches: [Shelf.launch("next", at: evening)]).label,
      "Next Launch, Launch next, December 23, 7:20 PM"
    )
    XCTAssertEqual(
      try item("launch-next", launches: [Shelf.launch("next", at: evening, precision: .day)]).label,
      "Next Launch, Launch next, December 23"
    )
    let recorded = Shelf.video("v", minutesAgo: 1440)
    XCTAssertEqual(try item("video-v", [recorded]).label, "Title v, December 22")
    let past = Shelf.past(2)
    XCTAssertEqual(
      try item("together-b1-b2", past.videos, launches: past.launches).label, "Launch Together, Launch p1 and Launch p2"
    )
  }

  func testARecordingOfAnotherYearNamesTheYear() throws {
    let old = try item("video-v", [Shelf.video("v", minutesAgo: 1440 * 365)])
    XCTAssertEqual(old.label, "Title v, December 23, 2025")
    XCTAssertEqual(old.contextTitle, "December 23, 2025")
  }

  func testOnlyAClipPutsTheTimeInPlaceOfTheTitle() throws {
    var launch = Shelf.launch("next", at: evening)
    let coming = Shelf.video("coming", minutesAgo: -600, launch: "next", state: .upcoming)
    let still = try item("launch-next", [coming], launches: [launch])
    XCTAssertNil(still.clipTitle)
    XCTAssertEqual(still.contextTitle, "Next Launch, December 23, 7:20 PM")
    XCTAssertEqual(still.summary, "Planned for December 23 at 7:20 PM\nAbout coming.")

    launch.countdownClipURL = Shelf.link("https://data.example.org/v1/shelf/next.m3u8")
    let clip = try item("launch-next", [coming], launches: [launch])
    XCTAssertEqual(clip.clipTitle, "December 23, 7:20 PM")
    XCTAssertEqual(clip.contextTitle, "Next Launch")
    XCTAssertEqual(clip.summary, "About coming.")
    XCTAssertEqual(clip.title, "Launch next", "the card keeps the mission's name")
    XCTAssertEqual(clip.section, "Next Launch, December 23, 7:20 PM", "the card's heading keeps the time")
  }

  func testALiveBroadcastNamesItsPlannedTimeOnlyWhileThatIsAhead() throws {
    let live = Shelf.video("now", live: true, launch: "l")
    XCTAssertEqual(
      try item("live-now", [live], launches: [Shelf.launch("l", at: evening)]).summary,
      "Planned for December 23 at 7:20 PM\nAbout now."
    )
    let flown = Shelf.launch("l", at: "2026-12-23T17:59:00Z")
    XCTAssertEqual(try item("live-now", [live], launches: [flown]).summary, "About now.")
    let dayOnly = Shelf.launch("l", at: evening, precision: .day)
    XCTAssertEqual(try item("live-now", [live], launches: [dayOnly]).summary, "About now.")
  }
}
