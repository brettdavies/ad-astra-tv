@testable import AdAstraCore
import XCTest

final class CatalogShelfDecodingTests: XCTestCase {
  private typealias Build = ManifestBuilder

  private func catalog(shelf: Any) throws -> Catalog {
    let data = Build.manifest(videos: [Build.video("v")], launches: [["id": "l", "title": "T"]], top: ["shelf": shelf])
    return try CatalogDecoder(hosts: Build.hosts()).decode(data)
  }

  func testABadEntryOrAnotherHostCostsOnlyItself() throws {
    let good = "\(Build.serverRoot)/shelf-pictures/a.jpg"
    let entries: [String: Any] = [
      "launch-l/12-29": good, "number": 7, "null": NSNull(), "nested": ["url": good],
      "host": "https://elsewhere.example/a.jpg", "words": "not an address",
    ]
    let catalog = try catalog(shelf: ["en": entries, "fr": 3])
    XCTAssertEqual(catalog.shelf, ["launch-l/12-29": URL(string: good)])
  }

  func testAShelfOfTheWrongKindLeavesTheListWhole() throws {
    for shelf in [7, "words", ["a"], NSNull(), ["en": 7], ["en": ["a"]]] as [Any] {
      let catalog = try catalog(shelf: shelf)
      XCTAssertEqual(catalog.shelf, [:])
      XCTAssertEqual(catalog.videos.map(\.id), ["v"])
      XCTAssertEqual(catalog.launches.map(\.id), ["l"])
    }
  }
}
