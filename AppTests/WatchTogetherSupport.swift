import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import UIKit
import XCTest

@MainActor
final class WatchTogetherRig {
  let fixture: AppFixture
  let surface = FakeSurface()

  var model: AppModel { fixture.model }

  init(videos: [[String: Any]]? = nil, launches: [[String: Any]]? = nil, test: XCTestCase) throws {
    fixture = try AppFixture(test: test)
    fixture.serve(ManifestFeed.data(videos ?? Self.videos, launches: launches ?? Self.launches))
  }

  static let ids = ["a", "b", "c"]

  static func address(_ id: String) -> URL {
    URL(string: "\(ManifestFeed.root)/v1/launches/launch-\(id).json")!
  }

  static var videos: [[String: Any]] {
    ids.enumerated().map { index, id in
      ManifestFeed.video(id, minutesAgo: 600 + Double(index) * 100, launchID: "launch-\(id)")
    }
  }

  static var data: Data { ManifestFeed.data(videos, launches: launches) }

  static var launches: [[String: Any]] {
    ids.map {
      ["id": "launch-\($0)", "title": "Launch \($0)", "url": address($0).absoluteString, "liftoffSignedOff": true]
    }
  }

  func start() async {
    model.start()
    let started = await waitUntil { !["opening", "trouble"].contains(self.model.screen.name) }
    XCTAssertTrue(started, "the app did not open")
  }

  func video(_ id: String) throws -> Video {
    try XCTUnwrap(model.services.catalog.state.catalog?.videos.first { $0.id == id }, "no video \(id)")
  }

  /// Plays `id` the way the viewer does: from the Gallery, or from Browse Videos.
  @discardableResult
  func watch(_ id: String, from origin: Origin = .gallery) async throws -> PlayerModel {
    if origin == .allVideos { model.handle(.allVideos) }
    try model.handle(.watch(video(id), WatchOptions()))
    return try attach()
  }

  @discardableResult
  func attach() throws -> PlayerModel {
    guard case let .player(player, _) = model.screen else {
      XCTFail("no player is shown: \(model.screen.name)")
      throw CancellationError()
    }
    player.start()
    player.attach(surface)
    return player
  }

  func tick(_ seconds: Int = 1) async {
    for _ in 0 ..< seconds {
      await settle()
      await fixture.advance(by: 1)
    }
    await settle()
  }

  var menus: [UIMenu] { surface.transportBarCustomMenuItems.compactMap { $0 as? UIMenu } }

  var multiviewMenu: UIMenu? { menus.first { $0.title == MultiviewButton.title } }

  var barItems: [UIMenuElement] { surface.transportBarCustomMenuItems }

  func action(_ title: String) -> UIAction? {
    (multiviewMenu?.children as? [UIAction])?.first { $0.title == title }
  }

  var fakePlayer: FakePlayer? { fixture.bin.players.last }
}
