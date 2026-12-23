import XCTest

@testable import AdAstraCore

final class CatalogLimitsTests: XCTestCase {
  private typealias B = ManifestBuilder

  private func decode(_ data: Data) throws -> Catalog {
    try CatalogDecoder(hosts: B.hosts()).decode(data)
  }

  private func padded(_ data: Data, to size: Int) -> Data {
    data + Data(repeating: 0x20, count: size - data.count)
  }

  func testAFileOverOneMegabyteIsRefusedAndOneAtTheLimitIsRead() throws {
    let base = B.manifest(videos: [B.video("a")])
    XCTAssertEqual(CatalogDecoder.maxBytes, 1_000_000)
    XCTAssertEqual(try decode(padded(base, to: 1_000_000)).videos.count, 1)
    XCTAssertThrowsError(try decode(padded(base, to: 1_000_001))) { error in
      XCTAssertEqual(error as? CatalogError, .tooLarge)
    }
  }

  func testOnlyTheFirstFiveHundredVideosAndTwoHundredLaunchesAreKept() throws {
    let videos = (1...501).map { B.video("v\($0)") }
    let launches = (1...201).map { ["id": "l\($0)", "title": "T"] as [String: Any] }
    let catalog = try decode(B.manifest(videos: videos, launches: launches))
    XCTAssertEqual(catalog.videos.count, 500)
    XCTAssertEqual(catalog.videos.last?.id, "v500")
    XCTAssertEqual(catalog.launches.count, 200)
    XCTAssertEqual(catalog.launches.last?.id, "l200")
  }

  func testADurationOverThirtyDaysIsDropped() throws {
    let long = B.video("a", ["durationSeconds": Int.max])
    let edge = B.video("b", ["durationSeconds": 2_592_000])
    let over = B.video("c", ["durationSeconds": 2_592_001])
    let catalog = try decode(B.manifest(videos: [long, edge, over]))
    XCTAssertEqual(catalog.videos.map(\.durationSeconds), [nil, 2_592_000, nil])
  }
}
