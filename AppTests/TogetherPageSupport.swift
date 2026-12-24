import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class TogetherPageRig {
  static let liftoff = ManifestFeed.now.addingTimeInterval(-3600)
  static let leadIn: Double = 400

  let fixture: AppFixture
  let ids: [String]
  private let rockets: [String: String]

  var model: AppModel { fixture.model }
  var services: AppServices { fixture.model.services }

  init(
    ids: [String] = ["a", "b", "c", "d"], rockets: [String: String] = [:], live: Bool = false, test: XCTestCase
  ) throws {
    self.ids = ids
    self.rockets = rockets
    fixture = try AppFixture(test: test)
    fixture.serve(catalogData(live: live))
  }

  static func address(_ id: String) -> URL {
    URL(string: "\(ManifestFeed.root)/v1/launches/launch-\(id).json")!
  }

  private func catalogData(live: Bool) -> Data {
    var videos = ids.enumerated().map { index, id in
      ManifestFeed.video(id, minutesAgo: 600 + Double(index) * 100, launchID: "launch-\(id)")
    }
    if live { videos.append(ManifestFeed.live("now")) }
    let entries: [[String: Any]] = ids.map { id in
      [
        "id": "launch-\(id)", "title": "Launch \(id)", "url": Self.address(id).absoluteString,
        "rocket": rockets[id] ?? "falcon-9",
      ]
    }
    return ManifestFeed.data(videos, launches: entries)
  }

  private func launchFile(_ id: String) throws -> Data {
    let stamp = ManifestFeed.now.formatted(.iso8601)
    return try JSONSerialization.data(withJSONObject: [
      "schemaVersion": 1, "id": "launch-\(id)", "generatedAt": stamp, "refreshSeconds": 3600,
      "status": "lifted-off", "liftoffAt": Self.liftoff.formatted(.iso8601), "clockCheckedAt": stamp, "events": [],
    ] as [String: Any])
  }

  func serveFiles(_ served: [String]? = nil, missing: Set<String> = []) throws {
    for id in ids {
      let works = (served?.contains(id) ?? true) && !missing.contains(id)
      try fixture.fetcher.reply(works ? .file(launchFile(id)) : .failure(URLError(.timedOut)), for: Self.address(id))
    }
  }

  func openPage() async {
    model.start()
    let started = await waitUntil { self.model.screen.name == "gallery" }
    XCTAssertTrue(started, "the app did not open")
    model.handle(.launchTogether)
  }

  var together: TogetherModel {
    guard let together = model.together else { fatalError("the page has no model") }
    return together
  }

  func choose(_ chosen: [String]) {
    for id in chosen { together.press(id) }
  }

  func sync() async {
    model.syncTogetherFiles()
    await settle()
  }

  func walk(_ seconds: Double) async {
    for _ in 0 ..< Int(seconds / MultiviewModel.togetherPollSeconds) {
      await fixture.advance(by: MultiviewModel.togetherPollSeconds)
    }
    await settle()
  }

  func start() async throws -> MultiviewModel {
    model.startTogether()
    let opened = await waitUntil { self.model.multiview?.tiles.isEmpty == false }
    XCTAssertTrue(opened, "the pictures did not open")
    return try XCTUnwrap(model.multiview)
  }

  func fake(_ id: String) -> FakePlayer {
    guard let player = model.multiview?.tile(id)?.player as? FakePlayer else { fatalError("no picture \(id)") }
    return player
  }

  func giveDates(to pictures: [String]) {
    for id in pictures { fake(id).dateOrigin = Self.liftoff.addingTimeInterval(-Self.leadIn) }
  }
}
