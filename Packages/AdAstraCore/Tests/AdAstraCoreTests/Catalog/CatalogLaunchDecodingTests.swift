import XCTest

@testable import AdAstraCore

final class CatalogLaunchDecodingTests: XCTestCase {
  private typealias B = ManifestBuilder

  func testBrokenLaunchEntriesAreSkippedAndEveryVideoStays() throws {
    let url = "\(B.serverRoot)/launches/ok.json"
    let launches: [[String: Any]] = [
      ["id": "ok", "title": "Fine", "url": url],
      ["id": "no-title", "url": url],
      ["id": "bad-time", "title": "T", "plannedLiftoffAt": "soon", "plannedPrecision": "minute"],
      ["id": "has space", "title": "T"],
    ]
    let videos = (1...3).map { B.video("v\($0)") }
    let catalog = try CatalogDecoder(hosts: B.hosts()).decode(B.manifest(videos: videos, launches: launches))
    XCTAssertEqual(catalog.launches.map(\.id), ["ok"])
    XCTAssertEqual(catalog.videos.map(\.id), ["v1", "v2", "v3"])
  }
}
