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

  func testBothFieldsAreReadByTheirNames() throws {
    let launches: [[String: Any]] = [
      ["id": "a", "title": "A", "rocket": "falcon-9", "landingSite": "drone-ship"],
      ["id": "b", "title": "B", "rocket": "falcon-heavy", "landingSite": "land"],
      ["id": "c", "title": "C", "rocket": "starship", "landingSite": "tower"],
    ]
    let catalog = try CatalogDecoder(hosts: Build.hosts()).decode(Build.manifest(launches: launches))
    XCTAssertEqual(catalog.launches.map(\.rocket), [.falcon9, .falconHeavy, .starship])
    XCTAssertEqual(catalog.launches.map(\.landingSite), [.droneShip, .land, .tower])
  }

  func testAMissingNullUnknownOrWronglyTypedFieldIsNilAndTheLaunchAndEveryVideoStay() throws {
    let launches: [[String: Any]] = [
      ["id": "missing", "title": "T"],
      ["id": "null", "title": "T", "rocket": NSNull(), "landingSite": NSNull()],
      ["id": "unknown", "title": "T", "rocket": "new-glenn", "landingSite": "balloon"],
      ["id": "number", "title": "T", "rocket": 9, "landingSite": 2],
      ["id": "list", "title": "T", "rocket": ["falcon-9"], "landingSite": ["land": true]],
      ["id": "flag", "title": "T", "rocket": true, "landingSite": false],
      ["id": "good", "title": "T", "rocket": "starship", "landingSite": "tower"],
    ]
    let videos = (1 ... 3).map { Build.video("v\($0)", ["launchId": "number"]) }
    let catalog = try CatalogDecoder(hosts: Build.hosts()).decode(Build.manifest(videos: videos, launches: launches))
    XCTAssertEqual(catalog.launches.map(\.id), ["missing", "null", "unknown", "number", "list", "flag", "good"])
    XCTAssertEqual(catalog.launches.dropLast().compactMap(\.rocket), [])
    XCTAssertEqual(catalog.launches.dropLast().compactMap(\.landingSite), [])
    XCTAssertEqual(catalog.launches.last?.rocket, .starship)
    XCTAssertEqual(catalog.videos.map(\.id), ["v1", "v2", "v3"])
  }

  func testOneBadFieldDoesNotCostTheOther() throws {
    let launches: [[String: Any]] = [
      ["id": "a", "title": "T", "rocket": 7, "landingSite": "land"],
      ["id": "b", "title": "T", "rocket": "falcon-9", "landingSite": 7],
    ]
    let catalog = try CatalogDecoder(hosts: Build.hosts()).decode(Build.manifest(launches: launches))
    XCTAssertEqual(catalog.launches.map(\.rocket), [nil, .falcon9])
    XCTAssertEqual(catalog.launches.map(\.landingSite), [.land, nil])
  }
}
