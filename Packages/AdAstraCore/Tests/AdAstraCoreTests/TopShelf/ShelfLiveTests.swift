@testable import AdAstraCore
import XCTest

final class ShelfLiveTests: XCTestCase {
  typealias Shelf = ShelfFixture

  private func liveCatalog(_ count: Int, generatedSecondsAgo: Double = 30) -> Catalog {
    let live = (0 ..< count).map { Shelf.video("live\($0 + 1)", live: true, minutesAgo: Double(($0 + 1) * 10)) }
    return Shelf.catalog(
      live + [Shelf.video("old")], launches: [Shelf.launch("next", at: "2026-12-23T20:02:00Z")],
      generatedSecondsAgo: generatedSecondsAgo
    )
  }

  func testOneLiveShowsFirstWithItsLinksAndExpiry() {
    let catalog = liveCatalog(1)
    let items = Shelf.items(catalog)
    XCTAssertEqual(items.map(\.identifier), ["live-live1", "launch-next", "video-old"])
    XCTAssertEqual(items[0].contextTitle, "Live Now")
    XCTAssertEqual(items[0].title, "Title live1")
    XCTAssertEqual(items[0].playLink, Shelf.link("adastratv://play/live1"))
    XCTAssertEqual(items[0].moreInfoLink, Shelf.link("adastratv://video/live1"))
    XCTAssertEqual(items[0].expiration, catalog.generatedAt.addingTimeInterval(600))
    XCTAssertEqual(items[0].fullImageURL, Shelf.link("\(Shelf.root)/live1-wide.jpg"))
  }

  func testEveryLiveBroadcastGetsAnItemNewestFirstUpToFive() {
    XCTAssertEqual(
      Shelf.items(liveCatalog(3)).map(\.identifier), ["live-live1", "live-live2", "live-live3", "launch-next", "video-old"]
    )
    XCTAssertEqual(Shelf.items(liveCatalog(5)).map(\.identifier).last, "live-live5")
    XCTAssertEqual(Shelf.items(liveCatalog(6)).count, 5)
  }

  func testLiveEntriesGoWhenTheManifestIsOverTenMinutesOld() {
    let items = Shelf.items(liveCatalog(2, generatedSecondsAgo: 601))
    XCTAssertEqual(items.map(\.identifier), ["launch-next", "video-old"])
  }

  func testAClockThatRunsFastMovesExpiryToTheDevicesOwnTime() {
    let catalog = liveCatalog(1)
    let fast = Shelf.items(catalog, offset: -1200)
    XCTAssertEqual(fast[0].expiration, catalog.generatedAt.addingTimeInterval(600 + 1200))
    let slow = Shelf.items(catalog, offset: 300)
    XCTAssertEqual(slow[0].expiration, catalog.generatedAt.addingTimeInterval(600 - 300))
  }

  func testAClockThatRunsFastMovesALaunchsExpiryToo() {
    let launch = Shelf.items(liveCatalog(0), offset: -1200).first { $0.identifier == "launch-next" }
    XCTAssertEqual(launch?.expiration, Fixture.date("2026-12-23T20:22:00Z"))
  }
}
