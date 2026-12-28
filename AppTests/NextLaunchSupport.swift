import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import Foundation
import XCTest

extension ManifestFeed {
  static func fileAddress(_ id: String) -> URL {
    guard let address = URL(string: "\(root)/v1/launches/\(id).json") else { preconditionFailure("bad address") }
    return address
  }

  static func plannedLaunch(
    _ id: String, at planned: Date?, precision: String = "minute", hasFile: Bool = true
  ) -> [String: Any] {
    var launch: [String: Any] = ["id": id, "title": "Launch \(id)"]
    if let planned {
      launch["plannedLiftoffAt"] = planned.formatted(.iso8601)
      launch["plannedPrecision"] = precision
    }
    if hasFile { launch["url"] = fileAddress(id).absoluteString }
    return launch
  }

  static func broadcast(_ id: String, of launch: String, state: String = "live") -> [String: Any] {
    var video = video(id, state: state, minutesAgo: 5)
    video["launchId"] = launch
    return video
  }

  static func launchFile(
    _ id: String, _ status: String, at now: Date, planned: Date? = nil, refresh: Int = 5, clockAge: Double = 0
  ) -> Data {
    var file: [String: Any] = [
      "schemaVersion": 1, "id": id, "generatedAt": now.formatted(.iso8601), "refreshSeconds": refresh,
      "status": status,
    ]
    if let planned {
      file["plannedLiftoffAt"] = planned.formatted(.iso8601)
      file["plannedPrecision"] = "minute"
    }
    if status == "scheduled" || status == "holding" {
      file["clockCheckedAt"] = now.addingTimeInterval(-clockAge).formatted(.iso8601)
    }
    if status == "lifted-off" { file["liftoffAt"] = now.formatted(.iso8601) }
    do {
      return try JSONSerialization.data(withJSONObject: file)
    } catch {
      preconditionFailure("the fixture file did not encode: \(error)")
    }
  }
}

extension AppFixture {
  var clock: Date { time.now }

  func publish(_ videos: [[String: Any]] = [], launches: [[String: Any]], photos: String? = nil) {
    let stamp = clock.addingTimeInterval(-30).formatted(.iso8601)
    serve(ManifestFeed.data(videos, launches: launches, photos: photos, generatedAt: stamp))
  }

  func serveFile(_ id: String, _ status: String, planned: Date? = nil, clockAge: Double = 0) {
    fetcher.reply(
      .file(ManifestFeed.launchFile(id, status, at: clock, planned: planned, clockAge: clockAge)),
      for: ManifestFeed.fileAddress(id)
    )
  }

  func openWith(_ videos: [[String: Any]] = [], launches: [[String: Any]]) async -> Bool {
    publish(videos, launches: launches)
    model.start()
    return await waitUntil { self.catalogIsFresh && self.model.screen.name != "opening" }
  }

  func refreshCatalog() async {
    await catalog.refresh()
    await settle()
  }

  func pass(_ seconds: Double, every interval: Double? = nil) async {
    await settle()
    let armed = time.pendingSleepers
    let step = interval ?? (seconds <= 60 ? 1.0 : 30.0)
    var left = seconds
    while left > 0 {
      let part = min(step, left)
      await advance(by: part)
      for _ in 0 ..< 200 where time.pendingSleepers < armed { await Task.yield() }
      left -= part
    }
    await settle()
  }

  func hasRequested(_ id: String) -> Bool {
    fetcher.requests.contains(ManifestFeed.fileAddress(id))
  }

  func hasFile(_ id: String) -> Bool {
    model.services.launches.launchFile(id) != nil
  }
}
