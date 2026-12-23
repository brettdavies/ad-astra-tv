@testable import AdAstraCore
import XCTest

final class CatalogLaunchDecodingTests: XCTestCase {
  private typealias Build = ManifestBuilder

  func testBrokenLaunchEntriesAreSkippedAndEveryVideoStays() throws {
    let url = "\(Build.serverRoot)/launches/ok.json"
    let launches: [[String: Any]] = [
      ["id": "ok", "title": "Fine", "url": url],
      ["id": "no-title", "url": url],
      ["id": "bad-time", "title": "T", "plannedLiftoffAt": "soon", "plannedPrecision": "minute"],
      ["id": "has space", "title": "T"],
    ]
    let videos = (1 ... 3).map { Build.video("v\($0)") }
    let catalog = try CatalogDecoder(hosts: Build.hosts()).decode(Build.manifest(videos: videos, launches: launches))
    XCTAssertEqual(catalog.launches.map(\.id), ["ok"])
    XCTAssertEqual(catalog.videos.map(\.id), ["v1", "v2", "v3"])
  }
}
