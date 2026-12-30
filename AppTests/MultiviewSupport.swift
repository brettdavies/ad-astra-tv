import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

enum MultiviewVideos {
  static let now = Date(timeIntervalSince1970: 1_800_000_000)

  static func video(_ id: String, minutesAgo: Double, live: Bool = true) -> Video {
    Video(
      id: id, title: "Title \(id)", description: "", date: now.addingTimeInterval(-minutesAgo * 60),
      state: live ? .live : .ended, streamURL: URL(string: PlaybackManifest.address(id)),
      durationSeconds: live ? nil : 3600
    )
  }

  static func live(_ count: Int) -> [Video] {
    (1 ... count).map { video("v\($0)", minutesAgo: Double($0)) }
  }
}

@MainActor
final class MultiviewRig {
  let model: MultiviewModel
  let made = MadePlayers()
  let time = ManualTime()
  let fetcher = StubFetcher()
  let catalog: CatalogStore
  let places: SavedPlaces
  let preferences: Preferences
  private(set) var allEnded = 0
  private(set) var spoken: [String] = []
  var holdsTimers = false
  private var isCatalogStarted = false

  init(live: [Video], first: Video? = nil, soundOn: String? = nil, test: XCTestCase) throws {
    let suite = "MultiviewTests.\(UUID().uuidString)"
    test.addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    let corrected = CorrectedTime(base: time)
    let reachability = StubReachability()
    let location = try CatalogLocation(address: nil)
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let catalog = CatalogStore(
      location: location, isDebug: true, fetcher: fetcher, time: corrected, reachability: reachability, folder: folder
    )
    let places = SavedPlaces(defaults: defaults)
    let preferences = Preferences(defaults: defaults)
    let made = made
    let services = AppServices(
      time: corrected, fetcher: fetcher, reachability: reachability, makePlayer: { made.make() },
      catalog: catalog, savedPlaces: places, preferences: preferences,
      launches: LaunchStore(location: location, fetcher: fetcher, time: corrected)
    )
    self.catalog = catalog
    self.places = places
    self.preferences = preferences
    let session = MultiviewSession(live: live, first: first, soundOn: soundOn)
    var ended: (@MainActor () -> Void)?
    var timers: (@MainActor () -> Bool)?
    model = MultiviewModel(
      services: services, session: session, holdsTimers: { timers?() ?? false }, onAllEnded: { ended?() }
    )
    ended = { [weak self] in self?.allEnded += 1 }
    timers = { [weak self] in self?.holdsTimers ?? false }
    model.announce = { [weak self] words in self?.spoken.append(words) }
    test.addTeardownBlock { @MainActor [model] in
      model.close()
      catalog.stop()
    }
  }

  func start() {
    model.start()
  }

  func publish(_ entries: [PlaybackManifest.Entry]) async {
    fetcher.reply(.file(manifest(entries)))
    if isCatalogStarted {
      await catalog.refresh()
    } else {
      isCatalogStarted = true
      catalog.start()
    }
    let wanted = Set(entries.map { "\($0.id) \($0.state ?? "")" })
    _ = await waitUntil {
      guard case let .ready(current, .fresh) = self.catalog.state else { return false }
      return Set(current.videos.map { "\($0.id) \($0.state.rawValue)" }) == wanted
    }
    await settle()
  }

  func entries(
    live count: Int, ended endedIDs: Set<String> = [], address: Bool = true, others: [String] = ["old1", "old2"]
  ) -> [PlaybackManifest.Entry] {
    var entries = (1 ... count).map { number -> PlaybackManifest.Entry in
      let id = "v\(number)"
      return endedIDs.contains(id)
        ? ended(id, address: address, minutes: Double(number)) : live(id, minutes: Double(number))
    }
    entries += others.enumerated().map { ended($1, minutes: 600 + Double($0)) }
    return entries
  }

  func publish(live count: Int, ended endedIDs: Set<String> = [], address: Bool = true) async {
    for id in endedIDs { fake(id).state = .waiting }
    await publish(entries(live: count, ended: endedIDs, address: address))
  }

  private func manifest(_ entries: [PlaybackManifest.Entry]) -> Data {
    let data = PlaybackManifest.data(entries, now: time.now)
    guard var root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
          let videos = root["videos"] as? [[String: Any]]
    else { return data }
    root["videos"] = videos.map { video in
      var video = video
      if (video["streamUrl"] as? String)?.isEmpty == true { video["streamUrl"] = nil }
      return video
    }
    return (try? JSONSerialization.data(withJSONObject: root)) ?? data
  }

  func advance(_ seconds: Double) async {
    await settle()
    await time.advance(by: seconds)
    await settle()
  }

  func live(_ id: String, minutes: Double = 1) -> PlaybackManifest.Entry {
    PlaybackManifest.Entry(id: id, state: "live", stream: PlaybackManifest.address(id), age: minutes * 60)
  }

  func ended(_ id: String, address: Bool = true, minutes: Double = 1) -> PlaybackManifest.Entry {
    PlaybackManifest.Entry(
      id: id, state: "ended", stream: address ? PlaybackManifest.address("\(id)-recording") : "", age: minutes * 60
    )
  }

  func tile(_ id: String) -> TileModel {
    guard let tile = model.tile(id) else { fatalError("no tile \(id)") }
    return tile
  }

  func fake(_ id: String) -> FakePlayer {
    guard let player = tile(id).player as? FakePlayer else { fatalError("tile \(id) has no fake player") }
    return player
  }

  var unmuted: [String] { model.tiles.filter { !fake($0.id).isMuted }.map(\.id) }
  var prioritized: [String] { model.tiles.filter { fake($0.id).hasHighNetworkPriority }.map(\.id) }
  var openPlayers: Int { made.all.filter { !$0.isClosed }.count }

  func show(_ ids: [String]? = nil) {
    for tile in model.tiles where ids?.contains(tile.id) ?? true {
      fake(tile.id).send(.firstFrame)
      tile.pictureChanged(true)
    }
  }

  func candidate(_ number: Int) async -> FakePlayer {
    _ = await waitUntil { self.made.all.count >= number && self.made.all[number - 1].loaded != nil }
    guard made.all.count >= number else {
      XCTFail("player \(number) was never made; \(made.all.count) exist")
      return FakePlayer()
    }
    return made.all[number - 1]
  }

  func tick(_ seconds: Int = 1, eachSecond: @MainActor () -> Void = {}) async {
    await settle()
    for _ in 0 ..< seconds {
      eachSecond()
      _ = await waitBriefly { self.time.pendingSleepers > 0 }
      let armed = time.pendingSleepers
      await time.advance(by: 1)
      for _ in 0 ..< 200 where time.pendingSleepers < armed { await Task.yield() }
    }
    await settle()
  }

  private func waitBriefly(_ condition: @MainActor () -> Bool) async -> Bool {
    for _ in 0 ..< 200 {
      if condition() { return true }
      try? await Task.sleep(for: .milliseconds(1))
    }
    return condition()
  }
}

extension MultiviewModel {
  /// A press on its own, once the hold after an earlier one is over.
  func performLater(_ button: ControlButton) {
    selectHold = nil
    perform(button)
  }

  func addLater(_ video: Video) {
    selectHold = nil
    add(video)
  }
}
