import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import Foundation
import XCTest

enum ManifestFeed {
  static let root = "http://127.0.0.1:8791"
  static let now = Date(timeIntervalSince1970: 1_798_056_000)

  static func video(
    _ id: String, kind: String = "broadcast", state: String = "ended", minutesAgo: Double = 60, stream: Bool = true,
    launchID: String? = nil
  ) -> [String: Any] {
    var video: [String: Any] = [
      "id": id, "kind": kind, "title": "Title \(id)", "description": "About \(id).",
      "date": now.addingTimeInterval(-minutesAgo * 60).formatted(.iso8601),
    ]
    if kind == "broadcast" { video["state"] = state }
    if stream { video["streamUrl"] = "\(root)/media/\(id)/master.m3u8" }
    if state != "live" { video["durationSeconds"] = 3600 }
    if let launchID { video["launchId"] = launchID }
    return video
  }

  static func live(_ id: String, minutesAgo: Double = 5) -> [String: Any] {
    video(id, state: "live", minutesAgo: minutesAgo)
  }

  static func launch(_ id: String) -> [String: Any] {
    ["id": id, "title": "Launch \(id)", "plannedLiftoffAt": now.addingTimeInterval(7200).formatted(.iso8601),
     "plannedPrecision": "minute"]
  }

  static func data(
    _ videos: [[String: Any]], launches: [[String: Any]] = [], photos: String? = nil, generatedAt: String = "2026-12-23T19:59:30Z"
  ) -> Data {
    var root: [String: Any] = [
      "schemaVersion": 1, "generatedAt": generatedAt, "refreshSeconds": 60, "videos": videos, "launches": launches,
    ]
    root["photos"] = photos
    do {
      return try JSONSerialization.data(withJSONObject: root)
    } catch {
      preconditionFailure("the fixture manifest did not encode: \(error)")
    }
  }

  static func launchAddress(_ id: String) -> URL {
    URL(string: "\(root)/v1/launches/launch-\(id).json")!
  }

  static func signedLaunchFile(_ id: String) throws -> Data {
    let stamp = now.formatted(.iso8601)
    return try JSONSerialization.data(withJSONObject: [
      "schemaVersion": 1, "id": "launch-\(id)", "generatedAt": stamp, "refreshSeconds": 3600,
      "status": "lifted-off", "liftoffAt": now.addingTimeInterval(-3600).formatted(.iso8601),
      "clockCheckedAt": stamp, "events": [], "liftoffAtSignedOff": true,
    ] as [String: Any])
  }
}

@MainActor
final class PlayerBin {
  private(set) var players: [FakePlayer] = []
  private(set) var closedBeforeEachNewPlayer: [Bool] = []

  func make() -> FakePlayer {
    closedBeforeEachNewPlayer.append(players.allSatisfy(\.isClosed))
    let player = FakePlayer()
    players.append(player)
    return player
  }
}

@MainActor
final class AppFixture {
  let time = ManualTime(now: ManifestFeed.now)
  let fetcher = StubFetcher()
  let reachability: StubReachability
  let bin: PlayerBin
  let catalog: CatalogStore
  let model: AppModel

  init(
    online: Bool = true, saved: Data? = nil, featureTypes: [any PlayerFeature.Type] = AppModel.defaultFeatureTypes,
    test: XCTestCase
  ) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "app-\(UUID().uuidString)")
    if let saved {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try saved.write(to: folder.appending(path: CatalogStore.savedFileName))
    }
    let suite = "AppModelTests.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    let reachability = StubReachability(isOnline: online)
    let corrected = CorrectedTime(base: time)
    let bin = PlayerBin()
    let location = try CatalogLocation(address: "\(ManifestFeed.root)/v1/catalog.json")
    let catalog = CatalogStore(
      location: location, isDebug: true,
      fetcher: fetcher, time: corrected, reachability: reachability, folder: folder
    )
    let preferences = Preferences(defaults: defaults)
    let services = AppServices(
      time: corrected, fetcher: fetcher, reachability: reachability, makePlayer: { bin.make() },
      catalog: catalog, savedPlaces: SavedPlaces(defaults: defaults), preferences: preferences,
      launches: LaunchStore(location: location, fetcher: fetcher, time: corrected)
    )
    self.reachability = reachability
    self.bin = bin
    self.catalog = catalog
    model = AppModel(services: services, featureTypes: featureTypes)
    test.addTeardownBlock { @MainActor [model] in
      model.stop()
      try? FileManager.default.removeItem(at: folder)
      defaults.removePersistentDomain(forName: suite)
    }
  }

  static func inTheList(test: XCTestCase) async throws -> AppFixture {
    let fixture = try AppFixture(test: test)
    fixture.serve(ManifestFeed.data([ManifestFeed.video("old")]))
    fixture.model.start()
    let ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok)
    return fixture
  }

  static func inASplit(ofRecordings count: Int, test: XCTestCase) async throws -> AppFixture {
    let fixture = try AppFixture(test: test)
    let old = (1 ... count).map { ManifestFeed.video("old\($0)", minutesAgo: Double($0) * 100) }
    fixture.serve(ManifestFeed.data(old))
    fixture.model.start()
    let listed = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(listed)
    let videos = try (1 ... count).map { index in
      try XCTUnwrap(fixture.catalog.state.catalog?.videos.first { $0.id == "old\(index)" })
    }
    fixture.model.handle(.multiview(.with(videos[0])))
    for video in videos.dropFirst() { fixture.model.multiview?.addLater(video) }
    XCTAssertEqual(fixture.bin.players.count, count)
    return fixture
  }

  func awayAndBack() async {
    model.scenePhaseChanged(.background)
    model.scenePhaseChanged(.active)
    let done = await waitUntil { !self.model.isReturning }
    XCTAssertTrue(done, "the return did not finish")
    await settle()
  }

  var openPlayers: Int {
    bin.players.filter { !$0.isClosed }.count
  }

  var catalogIsFresh: Bool {
    if case .ready(_, .fresh) = catalog.state { true } else { false }
  }

  func serve(_ data: Data) {
    fetcher.reply(.file(data))
  }

  func answer(_ data: Data) {
    serve(data)
    fetcher.answer(.file(data))
  }

  func startHanging(sleepers: Int) async throws {
    fetcher.reply(.hang)
    model.start()
    let ok = await waitForSleepers(sleepers)
    XCTAssertTrue(ok, "expected \(sleepers) timers, found \(time.pendingSleepers)")
  }

  func waitForSleepers(_ count: Int) async -> Bool {
    await waitUntil { self.time.pendingSleepers == count }
  }

  func advance(by seconds: Double) async {
    await time.advance(by: seconds)
  }
}

extension AppModel {
  /// The pages that Back leads through, the one on screen last.
  var trail: [String] { path.map(\.screen.name) }

  /// The video that the page on screen is told to give focus to.
  var returnVideo: String? {
    if case let .video(id)? = returnFocus { id } else { nil }
  }
}
