import XCTest

@testable import AdAstraCore

final class CatalogHostRuleTests: XCTestCase {
  private typealias B = ManifestBuilder

  private func decode(_ videos: [[String: Any]], launches: [[String: Any]] = [], debug: Bool = false, catalog: URL = B.server) throws -> Catalog {
    let hosts = StreamHosts(catalogURL: catalog, isDebug: debug, allowsSampleStreams: false)
    return try CatalogDecoder(hosts: hosts).decode(B.manifest(videos: videos, launches: launches))
  }

  func testAKnownStreamHostIsKept() throws {
    let kept = B.video("a", ["streamUrl": "https://prod-fastly-a.\(B.broadcastHost)/x/master.m3u8"])
    XCTAssertEqual(try decode([kept]).videos.map(\.id), ["a"])
  }

  func testAVideoWithAStreamOnAnyOtherHostIsSkippedAndTheRestStay() throws {
    let host = B.broadcastHost
    let bad = [
      "https://evil\(host)/a.m3u8",
      "https://\(host).example.com/a.m3u8",
      "https://example.com/\(host)",
      "https://\(host)@example.com/a.m3u8",
      "http://prod-fastly-p.\(host)/a.m3u8",
      "https://devstreaming-cdn.apple.com/videos/streaming/examples/a.m3u8",
      "not a url",
    ]
    var videos = [B.video("keep1")]
    videos += bad.enumerated().map { B.video("bad\($0.offset)", ["streamUrl": $0.element]) }
    videos.append(B.video("keep2"))
    XCTAssertEqual(try decode(videos).videos.map(\.id), ["keep1", "keep2"])
  }

  func testACaptionedAddressOnAnotherHostIsIgnoredAndThePlainOneStays() throws {
    let video = B.video("a", ["captionedStreamUrl": "https://example.com/captions/master.m3u8"])
    let decoded = try XCTUnwrap(try decode([video]).videos.first)
    XCTAssertNil(decoded.captionedStreamURL)
    XCTAssertEqual(decoded.playbackURLs.map(\.absoluteString), [B.broadcastStream])
  }

  func testACaptionedAddressOnAStreamHostIsIgnored() throws {
    let video = B.video("a", ["captionedStreamUrl": B.broadcastStream])
    XCTAssertNil(try decode([video]).videos.first?.captionedStreamURL)
  }

  func testPicturesAndFilesOnAnotherHostAreIgnored() throws {
    let video = B.video(
      "a",
      [
        "images": ["wide": "https://example.com/w.jpg", "small": "\(B.serverRoot)/images/s.jpg"],
        "momentsUrl": "https://example.com/m.json",
      ])
    let launch: [String: Any] = ["id": "l", "title": "T", "url": "https://example.com/l.json"]
    let catalog = try decode([video], launches: [launch])
    let decoded = try XCTUnwrap(catalog.videos.first)
    XCTAssertNil(decoded.images.wide)
    XCTAssertEqual(decoded.images.small?.absoluteString, "\(B.serverRoot)/images/s.jpg")
    XCTAssertNil(decoded.momentsURL)
    XCTAssertNil(catalog.launches.first?.url)
    XCTAssertEqual(catalog.launches.first?.title, "T")
  }

  func testAMissingImagesObjectLeavesTheVideo() throws {
    XCTAssertEqual(try decode([B.video("a", ["images": nil])]).videos.first?.images, VideoImages())
  }

  func testALocalHTTPAddressPassesInDebugAndNotInRelease() throws {
    let local = B.video(
      "a",
      [
        "streamUrl": "http://127.0.0.1:8791/media/a/master.m3u8",
        "images": ["wide": "http://127.0.0.1:8791/v1/images/w.jpg", "small": "http://127.0.0.1:8791/v1/images/s.jpg"],
      ])
    let other = B.video("b", ["streamUrl": "http://192.168.1.9:8791/media/b/master.m3u8"])
    let debug = try decode([local, other], debug: true, catalog: B.local)
    XCTAssertEqual(debug.videos.map(\.id), ["a"])
    XCTAssertNotNil(debug.videos.first?.images.wide)
    XCTAssertTrue(try decode([local, other], debug: false, catalog: B.local).videos.isEmpty)
  }
}
