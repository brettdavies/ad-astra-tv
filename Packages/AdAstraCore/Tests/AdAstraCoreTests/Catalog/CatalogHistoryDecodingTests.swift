@testable import AdAstraCore
import XCTest

final class CatalogHistoryDecodingTests: XCTestCase {
  private typealias Build = ManifestBuilder

  private func decode(_ history: Any?, hosts: StreamHosts = Build.hosts()) throws -> Catalog {
    let data = Build.manifest(videos: [Build.video("a"), Build.video("b")], top: ["history": history])
    return try CatalogDecoder(hosts: hosts).decode(data)
  }

  func testAGoodAddressIsKept() throws {
    let address = "\(Build.serverRoot)/history/6f7e7a24-a714-469a-a759-df8e2555893b.json"
    XCTAssertEqual(try decode(address).history, URL(string: address))
  }

  func testNoHistoryKeyGivesNone() throws {
    XCTAssertNil(try decode(nil).history)
  }

  func testAnAddressThatCannotBecomeAFileNameGivesNoHistoryAndKeepsTheVideos() throws {
    let root = Build.serverRoot
    let bad: [Any] = [
      "https://other.example/v1/history/a.json",
      "http://data.example.org/v1/history/a.json",
      "\(root)/history/../a.json",
      "\(root)/history/..%2Fa.json",
      "\(root)/history/..",
      "\(root)/history/.json",
      "\(root)/history/\(String(repeating: "a", count: 65)).json",
      "\(root)/history/a",
      "\(root)/history/a.json/",
      "\(root)/history/a.b.json",
      "\(root)/history/a b.json",
      "",
      7,
    ]
    for address in bad {
      let catalog = try decode(address)
      XCTAssertNil(catalog.history, "\(address)")
      XCTAssertEqual(catalog.videos.map(\.id), ["a", "b"], "\(address)")
    }
  }

  func testTheLongestNameThatIsStillAnIDIsKept() throws {
    let address = "\(Build.serverRoot)/history/\(String(repeating: "a", count: 64)).json"
    XCTAssertEqual(try decode(address).history, URL(string: address))
  }

  func testAPlainHTTPAddressOnTheDevelopmentServerIsKeptInADebugBuild() throws {
    let local = StreamHosts(catalogURL: Build.local, isDebug: true, allowsSampleStreams: false)
    let address = "http://127.0.0.1:8791/v1/history/a.json"
    let data = Build.manifest(videos: [Build.video("a")], top: ["history": address])
    XCTAssertEqual(try CatalogDecoder(hosts: local).decode(data).history, URL(string: address))
  }
}
