import AdAstraCore
@testable import AdAstraTV
import XCTest

final class ShelfLinkTests: XCTestCase {
  typealias Feed = ManifestFeed

  private func shelf(_ videos: [[String: Any]], launches: [[String: Any]]) throws -> [ShelfItem] {
    let location = try CatalogLocation(address: "\(Feed.root)/v1/catalog.json")
    let catalog = try CatalogDecoder(hosts: location.streamHosts(isDebug: true)).decode(Feed.data(videos, launches: launches))
    return ShelfPlan.items(in: catalog, now: Feed.now, calendar: .current)
  }

  private func flown(_ id: String) -> [String: Any] {
    ["id": id, "title": "Launch \(id)", "url": "\(Feed.root)/v1/launches/\(id).json", "liftoffSignedOff": true]
  }

  func testEveryLinkTheShelfBuildsIsOneTheAppReadsAsTheSameThing() throws {
    let live = try shelf([Feed.live("now"), Feed.video("old")], launches: [Feed.launch("next")])
    let rest = try shelf([Feed.video("old"), Feed.video("clip", kind: "posted-video", minutesAgo: 90)], launches: [Feed.launch("next")])
    let pair = try shelf(
      [Feed.video("a", minutesAgo: 120, launchID: "pa"), Feed.video("b", minutesAgo: 240, launchID: "pb")],
      launches: [flown("pa"), flown("pb")]
    )
    let expected: [String: (play: DeepLink?, more: DeepLink)] = [
      "live-now": (.play("now"), .video("now")),
      "launch-next": (nil, .countdown("next")),
      "video-old": (.play("old"), .video("old")),
      "video-clip": (.play("clip"), .video("clip")),
      "together-a-b": (.together("a", "b"), .together("a", "b")),
      "video-a": (.play("a"), .video("a")),
      "video-b": (.play("b"), .video("b")),
    ]
    let items = live + rest + pair
    XCTAssertEqual(Set(items.map(\.identifier)), Set(expected.keys))
    for item in items {
      let want = try XCTUnwrap(expected[item.identifier])
      XCTAssertEqual(item.playLink.flatMap { DeepLink(url: $0) }, want.play, item.identifier)
      XCTAssertEqual(DeepLink(url: item.moreInfoLink), want.more, item.identifier)
      let opensPage = ["video-old", "video-a", "video-b"].contains(item.identifier)
      XCTAssertEqual(DeepLink(url: item.selectLink), opensPage ? want.more : want.play ?? want.more, item.identifier)
    }
  }
}
