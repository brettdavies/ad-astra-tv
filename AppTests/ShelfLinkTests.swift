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

  func testTheShelfBuildsLinksWithTheAppsOwnScheme() {
    XCTAssertEqual(ShelfPlan.linkScheme, DeepLink.scheme)
  }

  func testEveryLinkTheShelfBuildsIsOneTheAppReadsAsTheSameThing() throws {
    let live = try shelf([Feed.live("now"), Feed.video("old")], launches: [Feed.launch("next")])
    let rest = try shelf([Feed.video("old"), Feed.video("clip", kind: "posted-video", minutesAgo: 90)], launches: [Feed.launch("next")])
    let expected: [String: (play: DeepLink?, more: DeepLink)] = [
      "live-now": (.play("now"), .video("now")),
      "launch-next": (nil, .countdown("next")),
      "video-old": (.play("old"), .video("old")),
      "video-clip": (.play("clip"), .video("clip")),
    ]
    let items = live + rest
    XCTAssertEqual(Set(items.map(\.identifier)), Set(expected.keys))
    for item in items {
      let want = try XCTUnwrap(expected[item.identifier])
      XCTAssertEqual(item.playLink.flatMap { DeepLink(url: $0) }, want.play, item.identifier)
      XCTAssertEqual(DeepLink(url: item.moreInfoLink), want.more, item.identifier)
    }
  }
}
