import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

struct Flight {
  let id: String
  var leadIn: Double
  var hoursAgo: Double
  var duration = 86400
  var events: [(String, Int)] = [("Max Q", 58), ("Booster Landing", 389)]
  var exactOffset: Double?
  var landings: [(title: String, at: Int)] = []
  var listsLandings = true
  var isListSigned = true
  var isFileSigned = true
  var hasCaptions = false

  var launchID: String { "launch-\(id)" }
  var address: URL { URL(string: "https://catalog.example/v1/launches/\(launchID).json")! }
  var liftoff: Date { MultiviewVideos.now.addingTimeInterval(-hoursAgo * 3600) }
  var exactLiftoff: Date? { exactOffset.map { liftoff.addingTimeInterval($0) } }
  var origin: Date { liftoff.addingTimeInterval(-leadIn) }

  var video: Video {
    Video(
      id: id, title: "Title \(id)", description: "", date: origin, state: .ended,
      streamURL: URL(string: PlaybackManifest.address(id)), durationSeconds: duration, launchID: launchID,
      captionedStreamURL: hasCaptions ? URL(string: "https://catalog.example/v1/\(id)-captions.m3u8") : nil
    )
  }
}

enum Flights {
  static let a = Flight(id: "a", leadIn: 2816, hoursAgo: 24)
  static let b = Flight(id: "b", leadIn: 2972, hoursAgo: 3, events: [("Max Q", 58), ("Splashdown", 250)])
  static let c = Flight(id: "c", leadIn: 1200, hoursAgo: 2)
  static let d = Flight(id: "d", leadIn: 600, hoursAgo: 1)
  static let e = Flight(id: "e", leadIn: 900, hoursAgo: 5)
}

@MainActor
final class Once {
  var fired = false
  var seen: String?
}

@MainActor
final class PlannedFlights {
  var queue: [Flight] = []
}

@MainActor
final class TogetherRig {
  let rig: MultiviewRig
  let flights: [String: Flight]
  private let planned = PlannedFlights()

  var model: MultiviewModel { rig.model }
  var together: LaunchTogether { rig.model.together }

  static func make(
    showing shown: [Flight], also extra: [Flight] = [], liveTiles: [Video] = [], liveInCatalog: [Video] = [],
    failing: Set<String> = [], test: XCTestCase
  ) async throws -> TogetherRig {
    let all = shown + extra
    let rig = try MultiviewRig(live: shown.map(\.video) + liveTiles, first: shown[0].video, test: test)
    let location = try CatalogLocation(address: nil)
    rig.fetcher.reply(.file(catalogData(all, live: liveTiles + liveInCatalog, now: rig.time.now)))
    for flight in all {
      let data = launchData(flight)
      rig.fetcher.reply(.file(data), for: flight.address)
      rig.fetcher.reply(.file(data), for: location.resolve(flight.address))
    }
    rig.catalog.start()
    let loaded = await waitUntil { rig.catalog.state.catalog != nil }
    XCTAssertTrue(loaded, "the catalog did not load")
    rig.start()
    let together = TogetherRig(rig: rig, flights: Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) }))
    for tile in rig.model.tiles { together.prepare(tile.id) }
    for id in failing { rig.fake(id).fail("cannot play") }
    await settle()
    let shownIDs = rig.model.tiles.map(\.id).filter { !failing.contains($0) }
    rig.show(shownIDs)
    let opened = await waitUntil { shownIDs.allSatisfy { rig.tile($0).phase != .opening } }
    XCTAssertTrue(opened, "the pictures did not leave .opening: \(shownIDs.map { "\($0) \(rig.tile($0).phase)" })")
    let files = await waitUntil {
      shown.allSatisfy { rig.model.services.launches.launchFile($0.launchID) != nil }
    }
    XCTAssertTrue(files, "the launch files did not load")
    return together
  }

  private init(rig: MultiviewRig, flights: [String: Flight]) {
    self.rig = rig
    self.flights = flights
    rig.made.configure = { [planned] player in
      guard !planned.queue.isEmpty else { return }
      let flight = planned.queue.removeFirst()
      player.dateOrigin = flight.origin
      player.duration = Double(flight.duration)
    }
  }

  private func prepare(_ id: String) {
    guard let flight = flights[id] else { return }
    let player = rig.fake(id)
    player.dateOrigin = flight.origin
    player.duration = Double(flight.duration)
  }

  func fake(_ id: String) -> FakePlayer { rig.fake(id) }

  func clock(_ id: String) -> Double { fake(id).position - (flights[id]?.leadIn ?? 0) }

  func set(_ id: String, clock: Double) { fake(id).position = (flights[id]?.leadIn ?? 0) + clock }

  func place(_ id: String, atClock clock: Double) -> Double { (flights[id]?.leadIn ?? 0) + clock }

  func offer(_ flight: Flight) { planned.queue.append(flight) }

  /// Serves `flight`'s launch file again and lets the store read the newer one.
  func republish(_ flight: Flight) async throws {
    let data = Self.launchData(flight)
    let location = try CatalogLocation(address: nil)
    rig.fetcher.reply(.file(data), for: flight.address)
    rig.fetcher.reply(.file(data), for: location.resolve(flight.address))
    await rig.advance(3600)
  }

  /// Waits for picture `id` to reach `phase`: a fixed settle can end before a failed start has handed the picture over.
  func reach(_ phase: TilePhase, of id: String) async {
    _ = await waitUntil { self.tile(id).phase == phase }
  }

  func turnOn() async {
    model.performLater(.launchTogether)
    await settle()
  }

  func perform(_ button: ControlButton) async {
    model.performLater(button)
    await settle()
  }

  /// Moves every playing picture on, then lets the model tick through the same time.
  func play(_ seconds: Double) async {
    var left = seconds
    await rig.tick(Int(seconds.rounded(.up))) {
      for tile in model.tiles {
        fake(tile.id).advance(by: min(left, 1))
      }
      left -= min(left, 1)
    }
  }

  func stall(_ id: String) async {
    fake(id).state = .waiting
    fake(id).isDry = true
    fake(id).send(.stalled)
    await settle()
  }

  /// How often the app itself moved this video; the group moves the others.
  func moves(_ id: String) -> Int { fake(id).seekTargets.count }

  /// How often the app itself moved any of the videos.
  var movesByTheApp: Int { model.tiles.reduce(0) { $0 + moves($1.id) } }

  /// Makes the player of a reconnect ready as `flight`, and waits until the video uses it.
  @discardableResult
  func comeBack(_ flight: Flight, candidate number: Int = 3) async throws -> FakePlayer {
    let candidate = await rig.candidate(number)
    candidate.dateOrigin = flight.origin
    candidate.duration = Double(flight.duration)
    candidate.send(.ready)
    let swapped = await waitUntil { self.tile(flight.id).player === candidate }
    XCTAssertTrue(swapped, "the new player was never used")
    await settle()
    return candidate
  }

  /// Publishes a catalog in which `video` has just gone live, and lets the model see it.
  func goLive(_ video: Video) async {
    rig.fetcher.reply(.file(Self.catalogData(Array(flights.values), live: [video], now: rig.time.now)))
    await rig.catalog.refresh()
    await settle()
  }

  private static func catalogData(_ flights: [Flight], live: [Video], now: Date) -> Data {
    let stamp = now.formatted(.iso8601)
    var videos: [[String: Any]] = flights.map { flight in
      [
        "id": flight.id, "kind": "broadcast", "title": "Title \(flight.id)", "description": "About \(flight.id).",
        "date": flight.origin.formatted(.iso8601), "streamUrl": PlaybackManifest.address(flight.id),
        "state": "ended", "durationSeconds": flight.duration, "launchId": flight.launchID,
      ].merging(flight.hasCaptions ? ["captionedStreamUrl": flight.video.captionedStreamURL?.absoluteString ?? ""] : [:]) { old, _ in old }
    }
    videos += live.map { video in
      [
        "id": video.id, "kind": "broadcast", "title": video.title, "description": "",
        "date": video.date.formatted(.iso8601), "streamUrl": PlaybackManifest.address(video.id), "state": "live",
      ]
    }
    let launches: [[String: Any]] = flights.map { flight in
      var entry: [String: Any] = ["id": flight.launchID, "title": "Launch \(flight.id)", "url": flight.address.absoluteString]
      if flight.listsLandings, !flight.landings.isEmpty { entry["landings"] = flight.landings.map(\.title) }
      if flight.isListSigned { entry["liftoffSignedOff"] = true }
      return entry
    }
    return json([
      "schemaVersion": 1, "generatedAt": stamp, "refreshSeconds": 3600, "videos": videos, "launches": launches,
    ])
  }

  private static func launchData(_ flight: Flight) -> Data {
    let stamp = MultiviewVideos.now.formatted(.iso8601)
    var file: [String: Any] = [
      "schemaVersion": 1, "id": flight.launchID, "generatedAt": stamp, "refreshSeconds": 3600,
      "status": "lifted-off", "liftoffAt": flight.liftoff.formatted(.iso8601), "clockCheckedAt": stamp,
      "liftoffAtSignedOff": flight.isFileSigned,
      "events": flight.events.map { ["kind": "other", "title": $0.0, "at": $0.1] as [String: Any] }
        + flight.landings.map {
          [
            "kind": "land-catch", "title": $0.title, "at": $0.at, "confirmed": true, "atSignedOff": flight.isFileSigned,
          ] as [String: Any]
        },
    ]
    if let exact = flight.exactLiftoff { file["liftoffExactAt"] = exactStamp(exact) }
    return json(file)
  }

  private static func exactStamp(_ date: Date) -> String {
    let millis = Int((date.timeIntervalSince1970 * 1000).rounded())
    let whole = Date(timeIntervalSince1970: Double(millis / 1000)).formatted(.iso8601)
    return "\(whole.dropLast()).\(String(format: "%03d", millis % 1000))Z"
  }

  private static func json(_ object: [String: Any]) -> Data {
    do { return try JSONSerialization.data(withJSONObject: object) } catch { preconditionFailure("\(error)") }
  }
}
