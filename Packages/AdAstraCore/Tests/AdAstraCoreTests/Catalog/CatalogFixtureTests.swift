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
      Expectation(name: "extras", videos: 1, live: 0, launches: 0, refresh: 60),
      Expectation(name: "hold", videos: 5, live: 1, launches: 3, refresh: 30),
      Expectation(name: "nothing-live", videos: 5, live: 0, launches: 4, refresh: 60),
      Expectation(name: "one-live", videos: 4, live: 1, launches: 3, refresh: 30),
      Expectation(name: "past-launch", videos: 1, live: 0, launches: 1, refresh: 60),
      Expectation(name: "scrub", videos: 5, live: 1, launches: 3, refresh: 30),
      Expectation(name: "short-title", videos: 1, live: 0, launches: 1, refresh: 60),
      Expectation(name: "three-live", videos: 7, live: 3, launches: 5, refresh: 30),
    ]
    for item in expected {
      let catalog = try CatalogDecoder(hosts: sampleHosts).decode(fixture(item.name))
      XCTAssertEqual(catalog.videos.count, item.videos, item.name)
      XCTAssertEqual(catalog.videos.filter(\.isLive).count, item.live, item.name)
      XCTAssertEqual(catalog.launches.count, item.launches, item.name)
      XCTAssertEqual(catalog.refreshSeconds, item.refresh, item.name)
    }
  }

  func testTheShortTitleExampleCarriesBothTitles() throws {
    let catalog = try CatalogDecoder(hosts: sampleHosts).decode(fixture("short-title"))
    let video = try XCTUnwrap(catalog.videos.first)
    XCTAssertEqual(video.shortTitle, "Carpool Mission")
    XCTAssertGreaterThan(video.title.count, 24)
    XCTAssertEqual(catalog.launches.first?.shortTitle, "Carpool Mission")
  }

  func testTheExtrasExampleCarriesItsMomentsAndCaptionedAddresses() throws {
    let catalog = try CatalogDecoder(hosts: sampleHosts).decode(fixture("extras"))
    let video = try XCTUnwrap(catalog.videos.first)
    XCTAssertEqual(video.momentsURL?.lastPathComponent, "moments.json")
    XCTAssertEqual(video.captionedStreamURL?.lastPathComponent, "master.m3u8")
    XCTAssertNil(video.launchID)
  }

  func testExampleStreamsOnAnAppleHostAreRefusedForAServerManifest() throws {
    let server = try StreamHosts(
      catalogURL: XCTUnwrap(URL(string: "https://data.example.org/v1/catalog.json")), isDebug: false, allowsSampleStreams: false
    )
    let catalog = try CatalogDecoder(hosts: server).decode(fixture("one-live"))
    XCTAssertTrue(catalog.videos.isEmpty)
  }
}
