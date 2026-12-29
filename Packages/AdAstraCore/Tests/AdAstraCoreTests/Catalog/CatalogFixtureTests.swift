@testable import AdAstraCore
import XCTest

final class CatalogFixtureTests: XCTestCase {
  private let sampleHosts = StreamHosts(
    catalogURL: CatalogLocation.sampleManifestURL, isDebug: false, allowsSampleStreams: true
  )

  private func fixture(_ name: String) throws -> Data {
    let root = try XCTUnwrap(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
    return try Data(contentsOf: root.appending(path: "\(name)/catalog.json"))
  }

  private struct Expectation {
    let name: String
    let videos: Int
    let live: Int
    let launches: Int
    let refresh: Int
  }

  func testEveryContractExampleDecodesWithItsExpectedCounts() throws {
    let expected = [
      Expectation(name: "extras", videos: 0, live: 0, launches: 0, refresh: 60),
      Expectation(name: "hold", videos: 4, live: 1, launches: 3, refresh: 30),
      Expectation(name: "nothing-live", videos: 4, live: 0, launches: 4, refresh: 60),
      Expectation(name: "one-live", videos: 3, live: 1, launches: 3, refresh: 30),
      Expectation(name: "past-launch", videos: 1, live: 0, launches: 1, refresh: 60),
      Expectation(name: "scrub", videos: 4, live: 1, launches: 3, refresh: 30),
      Expectation(name: "short-title", videos: 1, live: 0, launches: 1, refresh: 60),
      Expectation(name: "three-live", videos: 6, live: 3, launches: 5, refresh: 30),
    ]
    for item in expected {
      let catalog = try CatalogDecoder(hosts: sampleHosts).decode(fixture(item.name))
      XCTAssertEqual(catalog.videos.count, item.videos, item.name)
      XCTAssertEqual(catalog.videos.filter(\.isLive).count, item.live, item.name)
      XCTAssertEqual(catalog.launches.count, item.launches, item.name)
      XCTAssertEqual(catalog.refreshSeconds, item.refresh, item.name)
    }
  }
}
