@testable import AdAstraCore
import XCTest

final class CatalogHostRuleTests: XCTestCase {
  private typealias Build = ManifestBuilder

  private func decode(_ videos: [[String: Any]], launches: [[String: Any]] = [], debug: Bool = false, catalog: URL = Build.server) throws -> Catalog {
    let hosts = StreamHosts(catalogURL: catalog, isDebug: debug, allowsSampleStreams: false)
    return try CatalogDecoder(hosts: hosts).decode(Build.manifest(videos: videos, launches: launches))
  }

  func testAKnownStreamHostIsKept() throws {
    let kept = Build.video("a", ["streamUrl": "https://prod-fastly-a.\(Build.broadcastHost)/x/master.m3u8"])
    XCTAssertEqual(try decode([kept]).videos.map(\.id), ["a"])
  }

  func testAVideoWithAStreamOnAnyOtherHostIsSkippedAndTheRestStay() throws {
    let host = Build.broadcastHost
    let bad = [
      "https://evil\(host)/a.m3u8",
      "https://\(host).example.com/a.m3u8",
      "https://example.com/\(host)",
      "https://\(host)@example.com/a.m3u8",
      "http://prod-fastly-p.\(host)/a.m3u8",
      "https://devstreaming-cdn.apple.com/videos/streaming/examples/a.m3u8",
      "not a url",
    ]
    var videos = [Build.video("keep1")]
    videos += bad.enumerated().map { Build.video("bad\($0.offset)", ["streamUrl": $0.element]) }
    videos.append(Build.video("keep2"))
    XCTAssertEqual(try decode(videos).videos.map(\.id), ["keep1", "keep2"])
  }

  func testACaptionedAddressOnAnotherHostIsIgnoredAndThePlainOneStays() throws {
    let video = Build.video("a", ["captionedStreamUrl": "https://example.com/captions/master.m3u8"])
    let decoded = try XCTUnwrap(try decode([video]).videos.first)
    XCTAssertNil(decoded.captionedStreamURL)
    XCTAssertEqual(decoded.playbackURLs.map(\.absoluteString), [Build.broadcastStream])
  }

  func testACaptionedAddressOnAStreamHostIsIgnored() throws {
    let video = Build.video("a", ["captionedStreamUrl": Build.broadcastStream])
    XCTAssertNil(try decode([video]).videos.first?.captionedStreamURL)
  }

  func testPicturesAndFilesOnAnotherHostAreIgnored() throws {
    let video = Build.video(
      "a",
      [
        "images": ["wide": "https://example.com/w.jpg", "small": "\(Build.serverRoot)/images/s.jpg"],
        "momentsUrl": "https://example.com/m.json",
      ]
    )
    let launch: [String: Any] = ["id": "l", "title": "T", "url": "https://example.com/l.json"]
    let catalog = try decode([video], launches: [launch])
    let decoded = try XCTUnwrap(catalog.videos.first)
    XCTAssertNil(decoded.images.wide)
    XCTAssertEqual(decoded.images.small?.absoluteString, "\(Build.serverRoot)/images/s.jpg")
    XCTAssertNil(decoded.momentsURL)
    XCTAssertNil(catalog.launches.first?.url)
    XCTAssertEqual(catalog.launches.first?.title, "T")
  }

  func testAMissingImagesObjectLeavesTheVideo() throws {
    XCTAssertEqual(try decode([Build.video("a", ["images": nil])]).videos.first?.images, VideoImages())
  }

  func testALocalHTTPAddressPassesInDebugAndNotInRelease() throws {
    let local = Build.video(
      "a",
      [
        "streamUrl": "http://127.0.0.1:8791/media/a/master.m3u8",
        "images": ["wide": "http://127.0.0.1:8791/v1/images/w.jpg", "small": "http://127.0.0.1:8791/v1/images/s.jpg"],
      ]
    )
    let other = Build.video("b", ["streamUrl": "http://192.168.1.9:8791/media/b/master.m3u8"])
    let debug = try decode([local, other], debug: true, catalog: Build.local)
    XCTAssertEqual(debug.videos.map(\.id), ["a"])
    XCTAssertNotNil(debug.videos.first?.images.wide)
    XCTAssertTrue(try decode([local, other], debug: false, catalog: Build.local).videos.isEmpty)
  }
}
