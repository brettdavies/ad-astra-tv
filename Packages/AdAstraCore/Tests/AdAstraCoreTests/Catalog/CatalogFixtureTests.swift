import XCTest

@testable import AdAstraCore

final class CatalogFixtureTests: XCTestCase {
  private let sampleHosts = StreamHosts(
    catalogURL: CatalogLocation.sampleManifestURL, isDebug: false, allowsSampleStreams: true)

  private func fixture(_ name: String) throws -> Data {
    let root = try XCTUnwrap(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
    return try Data(contentsOf: root.appending(path: "\(name)/catalog.json"))
  }

  func testEveryContractExampleDecodesWithItsExpectedCounts() throws {
    let expected: [(name: String, videos: Int, live: Int, launches: Int, refresh: Int)] = [
      ("extras", 1, 0, 0, 60),
      ("hold", 5, 1, 3, 30),
      ("nothing-live", 5, 0, 4, 60),
      ("one-live", 4, 1, 3, 30),
      ("past-launch", 1, 0, 1, 60),
      ("scrub", 5, 1, 3, 30),
      ("short-title", 1, 0, 1, 60),
      ("three-live", 7, 3, 5, 30),
    ]
    for item in expected {
      let catalog = try CatalogDecoder(hosts: sampleHosts).decode(try fixture(item.name))
      XCTAssertEqual(catalog.videos.count, item.videos, item.name)
      XCTAssertEqual(catalog.videos.filter(\.isLive).count, item.live, item.name)
      XCTAssertEqual(catalog.launches.count, item.launches, item.name)
      XCTAssertEqual(catalog.refreshSeconds, item.refresh, item.name)
    }
  }

  func testTheShortTitleExampleCarriesBothTitles() throws {
    let catalog = try CatalogDecoder(hosts: sampleHosts).decode(try fixture("short-title"))
    let video = try XCTUnwrap(catalog.videos.first)
    XCTAssertEqual(video.shortTitle, "Carpool Mission")
    XCTAssertGreaterThan(video.title.count, 24)
    XCTAssertEqual(catalog.launches.first?.shortTitle, "Carpool Mission")
  }

  func testTheExtrasExampleCarriesItsMomentsAndCaptionedAddresses() throws {
    let catalog = try CatalogDecoder(hosts: sampleHosts).decode(try fixture("extras"))
    let video = try XCTUnwrap(catalog.videos.first)
    XCTAssertEqual(video.momentsURL?.lastPathComponent, "moments.json")
    XCTAssertEqual(video.captionedStreamURL?.lastPathComponent, "master.m3u8")
    XCTAssertNil(video.launchID)
  }

  func testExampleStreamsOnAnAppleHostAreRefusedForAServerManifest() throws {
    let server = StreamHosts(
      catalogURL: URL(string: "https://data.example.org/v1/catalog.json")!, isDebug: false, allowsSampleStreams: false)
    let catalog = try CatalogDecoder(hosts: server).decode(try fixture("one-live"))
    XCTAssertTrue(catalog.videos.isEmpty)
  }
}
