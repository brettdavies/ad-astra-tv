import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import UIKit
import XCTest

@MainActor
final class MadePlayers {
  private(set) var all: [FakePlayer] = []
  var configure: @MainActor (FakePlayer) -> Void = { _ in }

  var last: FakePlayer? { all.last }
  var open: Int { all.filter { !$0.isClosed }.count }

  func make() -> FakePlayer {
    let player = FakePlayer()
    configure(player)
    all.append(player)
    return player
  }
}

enum PlaybackManifest {
  static func address(_ name: String) -> String {
    "https://\(StreamHosts.broadcastHosts[1])/\(name).m3u8"
  }

  struct Entry {
    var id: String
    var state: String?
    var stream: String
    var captioned: String?
    var age: Double = 0
  }

  static func data(_ entries: [Entry], now: Date) -> Data {
    let stamp = ISO8601DateFormatter().string(from: now)
    let videos: [[String: Any]] = entries.map { entry in
      let date = ISO8601DateFormatter().string(from: now.addingTimeInterval(-entry.age))
      var video: [String: Any] = [
        "id": entry.id, "kind": "broadcast", "title": "Title \(entry.id)", "description": "About \(entry.id).",
        "date": date, "streamUrl": entry.stream,
      ]
      if let state = entry.state { video["state"] = state }
      if let captioned = entry.captioned { video["captionedStreamUrl"] = captioned }
      return video
    }
    let root: [String: Any] = [
      "schemaVersion": 1, "generatedAt": stamp, "refreshSeconds": 60, "videos": videos, "launches": [],
    ]
    do {
      return try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
    } catch {
      fatalError("manifest is not valid JSON: \(error)")
    }
  }
}

@MainActor
struct PlaybackFixture {
  let model: PlayerModel
  let player: FakePlayer
  let surface: FakeSurface
  let time: ManualTime
  let requests: RequestLog
  let places: SavedPlaces
  let fetcher: StubFetcher
  let catalog: CatalogStore
  let reachability: StubReachability
  let made: MadePlayers

  static func make(
    video: Video = .recorded,
    options: WatchOptions = WatchOptions(),
    lender: (any PlayerLender)? = nil,
    featureTypes: [any PlayerFeature.Type],
    player: FakePlayer = FakePlayer(),
    test: XCTestCase
  ) throws -> PlaybackFixture {
    let suite = "PlaybackFeatureTests.\(UUID().uuidString)"
    test.addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    let time = ManualTime()
    let corrected = CorrectedTime(base: time)
    let reachability = StubReachability()
    let fetcher = StubFetcher()
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let places = SavedPlaces(defaults: defaults)
    let location = try CatalogLocation(address: nil)
    let catalog = CatalogStore(
      location: location, isDebug: true, fetcher: fetcher, time: corrected,
      reachability: reachability, folder: folder
    )
    let made = MadePlayers()
    let services = AppServices(
      time: corrected, fetcher: fetcher, reachability: reachability, makePlayer: { made.make() },
      catalog: catalog, savedPlaces: places, preferences: Preferences(defaults: defaults),
      launches: LaunchStore(location: location, fetcher: fetcher, time: corrected)
    )
    let log = RequestLog()
    let model = PlayerModel(
      video: video, player: player, services: services, options: options, lender: lender,
      featureTypes: featureTypes, loadArtwork: { _ in nil }, request: { log.record($0) }
    )
    test.addTeardownBlock { @MainActor in
      model.close()
      catalog.stop()
    }
    return PlaybackFixture(
      model: model, player: player, surface: FakeSurface(), time: time, requests: log, places: places,
      fetcher: fetcher, catalog: catalog, reachability: reachability, made: made
    )
  }

  func startAndAttach() {
    model.start()
    model.attach(surface)
  }

  func tick(_ seconds: Int = 1) async {
    await settle()
    for _ in 0 ..< seconds {
      _ = await waitUntil { time.pendingSleepers > 0 }
      let armed = time.pendingSleepers
      await time.advance(by: 1)
      _ = await waitUntil { time.pendingSleepers >= armed }
    }
    await settle()
  }

  func publish(_ entries: [PlaybackManifest.Entry], started: Bool) async {
    fetcher.reply(.file(PlaybackManifest.data(entries, now: time.now)))
    if started {
      let refresh: @MainActor () async -> Void = catalog.refresh
      await refresh()
    } else {
      catalog.start()
    }
    let ids = entries.map(\.id)
    _ = await waitUntil {
      guard case let .ready(current, .fresh) = catalog.state else { return false }
      return current.videos.map(\.id) == ids && current.videos.map { $0.streamURL?.absoluteString } == entries.map(\.stream)
        && current.videos.map { $0.state?.rawValue } == entries.map(\.state)
    }
    await settle()
  }

  func candidate(_ number: Int? = nil) async -> FakePlayer {
    let want = number ?? max(made.all.count, 1)
    _ = await waitUntil { made.all.count >= want && made.all[want - 1].loaded != nil }
    return made.all.indices.contains(want - 1) ? made.all[want - 1] : player
  }

  func candidateReady(_ number: Int? = nil) async -> FakePlayer {
    let candidate = await candidate(number)
    candidate.send(.ready)
    await settle()
    return candidate
  }

  var watched: [(video: Video, options: WatchOptions)] {
    requests.requests.compactMap { request -> (video: Video, options: WatchOptions)? in
      guard case let .watch(video, options) = request else { return nil }
      return (video, options)
    }
  }

  var contextual: [String] { surface.contextualActions.map(\.title) }
  var infoTitles: [String] { surface.infoViewActions?.map(\.title) ?? [] }
  var overlayShown: Bool { model.overlay != nil }
  var coverShown: Bool { model.cover != nil }
  var subtitle: String? { model.metadata.subtitle }
  var panelLines: [String] { model.metadata.panelLines }
}

@MainActor
extension XCTestCase {
  func trigger(_ action: UIAction) {
    action.performWithSender(nil, target: nil)
  }

  func assertNoPlayerLeaked(_ fixture: PlaybackFixture, file: StaticString = #filePath, line: UInt = #line) {
    for candidate in fixture.made.all where !candidate.isClosed {
      XCTAssertTrue(candidate === fixture.model.player, "a made player is open and not on screen", file: file, line: line)
    }
    if !fixture.player.isClosed {
      XCTAssertTrue(fixture.player === fixture.model.player, "the first player is open and not on screen", file: file, line: line)
    }
  }
}

extension PlayerMetadata {
  var panelLines: [String] { description?.components(separatedBy: "\n") ?? [] }
}

extension Video {
  static let captioned = Video(
    id: "captioned", kind: .postedVideo, title: "With captions", description: "About it.",
    date: Date(timeIntervalSince1970: 1_800_000_000),
    streamURL: URL(string: PlaybackManifest.address("plain")), durationSeconds: 600,
    captionedStreamURL: URL(string: PlaybackManifest.address("captioned"))
  )
}
