@testable import AdAstraCore
import Foundation

enum ManifestBuilder {
  static let appleStream =
    "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8"
  static let broadcastHost = StreamHosts.broadcastHosts[0]
  static let broadcastStream = "https://prod-fastly-p.\(broadcastHost)/a/master.m3u8"
  static let serverRoot = "https://data.example.org/v1"

  static let server = URL(string: "\(serverRoot)/catalog.json")!
  static let local = URL(string: "http://127.0.0.1:8791/v1/catalog.json")!

  static func hosts(debug: Bool = false) -> StreamHosts {
    StreamHosts(catalogURL: server, isDebug: debug, allowsSampleStreams: false)
  }

  static func video(_ id: String, _ changes: [String: Any?] = [:]) -> [String: Any] {
    var video: [String: Any] = [
      "id": id,
      "kind": "broadcast",
      "title": "Title \(id)",
      "description": "A guest line.",
      "date": "2026-12-01T10:00:00Z",
      "state": "ended",
      "streamUrl": broadcastStream,
      "durationSeconds": 3600,
      "images": [
        "wide": "\(serverRoot)/images/\(id)-wide.jpg",
        "small": "\(serverRoot)/images/\(id)-small.jpg",
      ],
    ]
    for (key, value) in changes {
      video[key] = value
    }
    return video
  }

  static func manifest(
    videos: [[String: Any]] = [],
    launches: [[String: Any]] = [],
    top: [String: Any?] = [:]
  ) -> Data {
    var root: [String: Any] = [
      "schemaVersion": 1,
      "generatedAt": "2026-12-23T20:00:00Z",
      "refreshSeconds": 60,
      "videos": videos,
      "launches": launches,
    ]
    for (key, value) in top {
      root[key] = value
    }
    do {
      return try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
    } catch {
      fatalError("manifest is not valid JSON: \(error)")
    }
  }

  static func date(_ string: String) -> Date {
    do {
      return try Date(string, strategy: .iso8601)
    } catch {
      fatalError("not an ISO 8601 date: \(string)")
    }
  }

  static func listing(_ ids: [String] = ["a"], generatedAt: String = "2026-12-23T19:59:00Z", refresh: Int = 60, live: [String] = []) -> Data {
    let videos = ids.map { id in live.contains(id) ? video(id, ["state": "live", "durationSeconds": nil]) : video(id) }
    return manifest(videos: videos, top: ["generatedAt": generatedAt, "refreshSeconds": refresh])
  }
}
