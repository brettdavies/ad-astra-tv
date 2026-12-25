@testable import AdAstraCore
import XCTest

final class CatalogLimitsTests: XCTestCase {
  private typealias Build = ManifestBuilder

  private func decode(_ data: Data) throws -> Catalog {
    try CatalogDecoder(hosts: Build.hosts()).decode(data)
  }

  private func padded(_ data: Data, to size: Int) -> Data {
    data + Data(repeating: 0x20, count: size - data.count)
  }

  func testAFileOverOneMegabyteIsRefusedAndOneAtTheLimitIsRead() throws {
    let base = Build.manifest(videos: [Build.video("a")])
    XCTAssertEqual(CatalogDecoder.maxBytes, 1_000_000)
    XCTAssertEqual(try decode(padded(base, to: 1_000_000)).videos.count, 1)
    XCTAssertThrowsError(try decode(padded(base, to: 1_000_001))) { error in
      XCTAssertEqual(error as? CatalogError, .tooLarge)
    }
  }

  func testOnlyTheFirstThousandVideosAndThousandLaunchesAreKept() throws {
    let videos = (1 ... 1001).map { Build.video("v\($0)") }
    let launches = (1 ... 1001).map { ["id": "l\($0)", "title": "T"] as [String: Any] }
    let catalog = try decode(Build.manifest(videos: videos, launches: launches))
    XCTAssertEqual(catalog.videos.count, 1000)
    XCTAssertEqual(catalog.videos.last?.id, "v1000")
    XCTAssertEqual(catalog.launches.count, 1000)
    XCTAssertEqual(catalog.launches.last?.id, "l1000")
  }

  func testADurationOverThirtyDaysIsDropped() throws {
    let long = Build.video("a", ["durationSeconds": Int.max])
    let edge = Build.video("b", ["durationSeconds": 2_592_000])
    let over = Build.video("c", ["durationSeconds": 2_592_001])
    let catalog = try decode(Build.manifest(videos: [long, edge, over]))
    XCTAssertEqual(catalog.videos.map(\.durationSeconds), [nil, 2_592_000, nil])
  }

  func testATitleOverTwoHundredScalarsIsCutAndOneAtTheLimitKeepsAll() throws {
    let over = String(repeating: "a", count: 201)
    let edge = String(repeating: "b", count: 200)
    let videos = [
      Build.video("a", ["title": over, "shortTitle": over]),
      Build.video("b", ["title": edge, "shortTitle": edge]),
    ]
    let launches: [[String: Any]] = [["id": "l1", "title": over, "shortTitle": over]]
    let catalog = try decode(Build.manifest(videos: videos, launches: launches))
    XCTAssertEqual(CatalogDecoder.maxTitleScalars, 200)
    XCTAssertEqual(catalog.videos.map(\.title.unicodeScalars.count), [200, 200])
    XCTAssertEqual(catalog.videos.map { $0.shortTitle?.unicodeScalars.count }, [200, 200])
    XCTAssertEqual(catalog.launches.map(\.title.unicodeScalars.count), [200])
    XCTAssertEqual(catalog.launches.map { $0.shortTitle?.unicodeScalars.count }, [200])
  }
}
