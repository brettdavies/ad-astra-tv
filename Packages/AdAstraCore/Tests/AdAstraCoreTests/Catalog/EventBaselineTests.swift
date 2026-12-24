@testable import AdAstraCore
import XCTest

final class EventBaselineTests: XCTestCase {
  private func catalog(_ ids: [String]) -> Catalog {
    Catalog(
      generatedAt: Date(timeIntervalSince1970: 1_800_000_000), refreshSeconds: 60,
      videos: ids.map { Video(id: $0, kind: .broadcast, title: $0, description: "", date: Date(timeIntervalSince1970: 1_700_000_000)) },
      launches: []
    )
  }

  func testVideosCarriedWhileTheSecondFileIsMissingAreCappedAtTheVideoLimit() {
    let count = CatalogDecoder.maxVideos + 200
    var baseline = EventBaseline()
    _ = baseline.advance(to: catalog((0 ..< count).map { "old-\($0)" }), complete: false)
    _ = baseline.advance(to: catalog(["new"]), complete: false)
    let events = baseline.advance(to: catalog(["new"]), complete: true)
    guard case let .removed(videos)? = events.first else { return XCTFail("\(events)") }
    XCTAssertEqual(videos.count, CatalogDecoder.maxVideos)
  }
}
