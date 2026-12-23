@testable import AdAstraCore
import XCTest

final class CatalogLocationTests: XCTestCase {
  func testEmptyOrMissingMeansTheBundledSample() throws {
    for address in [nil, "", "   "] as [String?] {
      let location = try CatalogLocation(address: address)
      XCTAssertTrue(location.isBundledSample)
      XCTAssertEqual(location.manifestURL, CatalogLocation.sampleManifestURL)
    }
  }

  func testAnAddressIsUsedAsGiven() throws {
    let https = try CatalogLocation(address: "https://data.example.org/v1/catalog.json")
    XCTAssertFalse(https.isBundledSample)
    XCTAssertEqual(https.manifestURL.absoluteString, "https://data.example.org/v1/catalog.json")
    let http = try CatalogLocation(address: " http://127.0.0.1:8791/v1/catalog.json\n")
    XCTAssertEqual(http.manifestURL.absoluteString, "http://127.0.0.1:8791/v1/catalog.json")
  }

  func testAnInvalidAddressNeverBecomesTheSample() {
    for address in ["not a url", "ftp://data.example.org/catalog.json", "https://", "$(CATALOG_URL)", "https://exa mple.org/x", "/v1/catalog.json"] {
      XCTAssertThrowsError(try CatalogLocation(address: address), address) { error in
        XCTAssertEqual(error as? CatalogLocationError, .invalidAddress(address))
      }
    }
  }

  func testReadsTheAddressFromABundlesInfoPlist() throws {
    XCTAssertTrue(try CatalogLocation(bundle: makeBundle(address: "")).isBundledSample)
    let server = try CatalogLocation(bundle: makeBundle(address: "https://data.example.org/v1/catalog.json"))
    XCTAssertEqual(server.manifestURL.host, "data.example.org")
    XCTAssertThrowsError(try CatalogLocation(bundle: makeBundle(address: "bad address")))
    XCTAssertTrue(try CatalogLocation(bundle: makeBundle(address: nil)).isBundledSample)
  }

  func testTheSampleAddressesReadFromTheBundledFiles() throws {
    let location = try CatalogLocation(address: nil)
    let manifest = location.resolve(CatalogLocation.sampleManifestURL)
    XCTAssertTrue(manifest.isFileURL)
    XCTAssertEqual(manifest.lastPathComponent, "catalog.json")
    XCTAssertTrue(FileManager.default.fileExists(atPath: manifest.path))
    let launch = try location.resolve(XCTUnwrap(URL(string: "https://catalog.example/v1/launches/sample-a.json")))
    XCTAssertTrue(FileManager.default.fileExists(atPath: launch.path))
    let moments = try location.resolve(XCTUnwrap(URL(string: "https://CATALOG.example/v1/videos/sample-12/moments.json")))
    XCTAssertTrue(FileManager.default.fileExists(atPath: moments.path))
  }

  func testOtherAddressesAreLeftAlone() throws {
    let sample = try CatalogLocation(address: nil)
    let others = [
      "https://data.example.org/v1/catalog.json",
      "https://catalog.example/v2/catalog.json",
      "https://catalog.example/v1/",
      "https://catalog.example/v1/../../etc/hosts",
      "https://catalog.example/v1/launches/./a.json",
      "https://catalog.example/v1/launches/x%2F..%2F..%2Fa.json",
      "https://catalog.example/v1/%2e%2e/%2e%2e/a.json",
      "http://catalog.example/v1/catalog.json",
    ].map { URL(string: $0)! }
    for url in others {
      XCTAssertEqual(sample.resolve(url), url, url.absoluteString)
    }
    let server = try CatalogLocation(address: "https://data.example.org/v1/catalog.json")
    XCTAssertEqual(server.resolve(CatalogLocation.sampleManifestURL), CatalogLocation.sampleManifestURL)
  }

  func testOnlyTheBundledSampleAllowsAppleStreams() throws {
    let stream = try XCTUnwrap(URL(string: "https://devstreaming-cdn.apple.com/videos/streaming/examples/a.m3u8"))
    XCTAssertTrue(try CatalogLocation(address: nil).streamHosts(isDebug: false).allowsStream(stream))
    let server = try CatalogLocation(address: "https://data.example.org/v1/catalog.json")
    XCTAssertFalse(server.streamHosts(isDebug: true).allowsStream(stream))
  }

  private func makeBundle(address: String?) throws -> Bundle {
    let root = FileManager.default.temporaryDirectory
      .appending(path: "location-\(UUID().uuidString).bundle")
    let contents = root.appending(path: "Contents")
    try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
    addTeardownBlock { try? FileManager.default.removeItem(at: root) }
    var plist: [String: Any] = ["CFBundleIdentifier": "test.bundle.\(UUID().uuidString)"]
    plist["CATALOG_URL"] = address
    try (plist as NSDictionary).write(to: contents.appending(path: "Info.plist"))
    return try XCTUnwrap(Bundle(url: root))
  }
}
