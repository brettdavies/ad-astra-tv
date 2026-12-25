import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class TogetherPageRig {
  static let liftoff = ManifestFeed.now.addingTimeInterval(-3600)
  static let leadIn: Double = 400
  static let landingAt = 380
  static let shipLandingAt = 3000

  let fixture: AppFixture
  let ids: [String]
  private let rockets: [String: String]
  private let landings: [String: [String]]
  private var readable: Set<String> = []

  var model: AppModel { fixture.model }
  var services: AppServices { fixture.model.services }

  init(
    ids: [String] = ["a", "b", "c", "d"], rockets: [String: String] = [:], landings: [String: [String]] = [:],
    live: Bool = false, alsoLive: [String] = [], test: XCTestCase
  ) throws {
    self.ids = ids
    self.rockets = rockets
    self.landings = landings
    fixture = try AppFixture(test: test)
    fixture.serve(catalogData(live: live, alsoLive: alsoLive))
  }

  static func address(_ id: String) -> URL {
    URL(string: "\(ManifestFeed.root)/v1/launches/launch-\(id).json")!
  }

  private func catalogData(live: Bool, alsoLive: [String]) -> Data {
    var videos = ids.enumerated().map { index, id in
      ManifestFeed.video(id, minutesAgo: 600 + Double(index) * 100, launchID: "launch-\(id)")
    }
    if live { videos.append(ManifestFeed.live("now")) }
    videos += alsoLive.map { ManifestFeed.live($0) }
    let entries: [[String: Any]] = ids.map { id in
      var entry: [String: Any] = [
        "id": "launch-\(id)", "title": "Launch \(id)", "url": Self.address(id).absoluteString,
        "rocket": rockets[id] ?? "falcon-9", "liftoffSignedOff": true,
      ]
      if let titles = landings[id] { entry["landings"] = titles }
      return entry
    }
    return ManifestFeed.data(videos, launches: entries)
  }

  private func launchFile(_ id: String, liftedOff: Bool, signed: Bool = true, bare: Bool = false) throws -> Data {
    let stamp = ManifestFeed.now.formatted(.iso8601)
    let events: [[String: Any]] = bare ? [] : (landings[id] ?? []).map {
      [
        "kind": "land-catch", "title": $0, "at": $0.hasPrefix("Ship") ? Self.shipLandingAt : Self.landingAt,
        "confirmed": true, "atSignedOff": true,
      ]
    }
    var file: [String: Any] = [
      "schemaVersion": 1, "id": "launch-\(id)", "generatedAt": stamp, "refreshSeconds": 3600,
      "status": liftedOff ? "lifted-off" : "scrubbed", "clockCheckedAt": stamp, "events": events,
      "liftoffAtSignedOff": signed,
    ]
    if liftedOff { file["liftoffAt"] = Self.liftoff.formatted(.iso8601) }
    return try JSONSerialization.data(withJSONObject: file)
  }

  /// `bare` files hold no landing event, whatever their list entries say.
  func serveFiles(
    _ served: [String]? = nil, missing: Set<String> = [], scrubbed: Set<String> = [], unsigned: Set<String> = [],
    bare: Set<String> = []
  ) throws {
    for id in ids {
      let works = (served?.contains(id) ?? true) && !missing.contains(id)
      let file = try launchFile(
        id, liftedOff: !scrubbed.contains(id), signed: !unsigned.contains(id), bare: bare.contains(id)
      )
      if works { readable.insert("launch-\(id)") } else { readable.remove("launch-\(id)") }
      try fixture.fetcher.reply(works ? .file(file) : .failure(URLError(.timedOut)), for: Self.address(id))
    }
  }

  func openPage() async {
    model.start()
    let started = await waitUntil { !["opening", "trouble"].contains(self.model.screen.name) }
    XCTAssertTrue(started, "the app did not open")
    model.handle(.launchTogether)
  }

  func openLandPage() async {
    model.start()
    let started = await waitUntil { !["opening", "trouble"].contains(self.model.screen.name) }
    XCTAssertTrue(started, "the app did not open")
    model.handle(.landTogether)
  }

  var together: TogetherModel {
    guard let together = model.together else { fatalError("the page has no model") }
    return together
  }

  func choose(_ chosen: [String]) {
    for id in chosen { together.press(id) }
  }

  /// Returns once every file Start would play, and that the fake server serves, is in the store.
  func sync() async {
    model.syncTogetherFiles()
    let wanted = (model.togetherPlan?.start ?? []).compactMap(\.launchID).filter { readable.contains($0) }
    let read = await waitUntil { wanted.allSatisfy { self.services.launches.launchFile($0) != nil } }
    XCTAssertTrue(read, "the launch files were not read")
    await settle()
  }

  func walk(_ seconds: Double) async {
    for _ in 0 ..< Int(seconds / MultiviewModel.togetherPollSeconds) {
      await fixture.advance(by: MultiviewModel.togetherPollSeconds)
    }
    await settle()
  }

  /// Steps on in halves of a second until the start has come on, then until its pictures have been started.
  func walkUntilStarted(_ multiview: MultiviewModel, atMost seconds: Double = 3) async {
    for _ in 0 ..< Int(seconds / 0.5) where !multiview.together.isOn { await walk(0.5) }
    let started = await waitUntil { multiview.together.isOn && multiview.together.run == nil }
    XCTAssertTrue(started, "the pictures were not started")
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

extension TogetherPageRig {
  func opened(choosing chosen: [String]) async throws -> MultiviewModel {
    await openPage()
    choose(chosen)
    await sync()
    return try await start()
  }

  func assertLinedUp(_ pictures: [String], file: StaticString = #filePath, line: UInt = #line) {
    for id in pictures {
      XCTAssertEqual(
        fake(id).starts.last?.seconds ?? -1, Self.leadIn - 30, accuracy: 0.5, "\(id) did not start 30 seconds before liftoff",
        file: file, line: line
      )
    }
  }

  func assertLinedUpOnLanding(
    _ pictures: [String], kind: LandingKind, file: StaticString = #filePath, line: UInt = #line
  ) {
    let landing = kind == .ship ? Self.shipLandingAt : Self.landingAt
    for id in pictures {
      XCTAssertEqual(
        fake(id).starts.last?.seconds ?? -1, Self.leadIn + Double(landing) - 60, accuracy: 0.5,
        "\(id) did not start 60 seconds before its \(kind) landing", file: file, line: line
      )
    }
  }
}
