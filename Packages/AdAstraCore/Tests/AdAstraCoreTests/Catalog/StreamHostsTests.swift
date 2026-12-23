@testable import AdAstraCore
import XCTest

final class StreamHostsTests: XCTestCase {
  private let server = URL(string: "https://data.example.org/v1/catalog.json")!
  private let local = URL(string: "http://127.0.0.1:8791/v1/catalog.json")!

  private func hosts(
    _ catalog: URL? = nil, debug: Bool = false, sample: Bool = false
  ) -> StreamHosts {
    StreamHosts(catalogURL: catalog ?? server, isDebug: debug, allowsSampleStreams: sample)
  }

  private func url(_ string: String) -> URL { URL(string: string)! }

  func testBroadcastHostsAreKept() {
    let hosts = hosts()
    XCTAssertTrue(hosts.allowsStream(url("https://prod-fastly-p.video.pscp.tv/a/master.m3u8")))
    XCTAssertTrue(hosts.allowsStream(url("https://prod-fastly-a.video.pscp.tv/a/master.m3u8")))
    XCTAssertTrue(hosts.allowsStream(url("https://video.pscp.tv/a/master.m3u8")))
    XCTAssertTrue(hosts.allowsStream(url("https://video.twimg.com/ext_tw_video/1/pu/pl/a.m3u8")))
  }

  func testHostMatchingIgnoresCase() {
    XCTAssertTrue(hosts().allowsStream(url("https://Prod-Fastly-P.VIDEO.pscp.TV/a.m3u8")))
  }

  func testLookAlikeHostsAreRefused() {
    let hosts = hosts()
    for bad in [
      "https://evilvideo.pscp.tv/a.m3u8",
      "https://video.pscp.tv.example.com/a.m3u8",
      "https://example.com/video.pscp.tv",
      "https://video.pscp.tv@example.com/a.m3u8",
      "https://example.com\\@video.pscp.tv/a.m3u8",
      "https://user:pw@video.pscp.tv/a.m3u8",
      "https://video.pscp.tv.:443/a.m3u8",
      "https://pscp.tv/a.m3u8",
      "https://twimg.com/a.m3u8",
      "https://video.twimg.com.example.com/a.m3u8",
    ] {
      guard let candidate = URL(string: bad) else { continue }
      XCTAssertFalse(hosts.allowsStream(candidate), bad)
    }
  }

  func testStreamsMustUseHTTPS() {
    let hosts = hosts()
    XCTAssertFalse(hosts.allowsStream(url("http://prod-fastly-p.video.pscp.tv/a.m3u8")))
    XCTAssertFalse(hosts.allowsStream(url("ftp://video.pscp.tv/a.m3u8")))
    XCTAssertFalse(hosts.allowsStream(url("file:///video.pscp.tv/a.m3u8")))
  }

  func testAppleSampleHostIsAllowedOnlyForTheBundledSample() {
    let sample = url("https://devstreaming-cdn.apple.com/videos/streaming/examples/a/master.m3u8")
    XCTAssertTrue(hosts(sample: true).allowsStream(sample))
    XCTAssertFalse(hosts(sample: false).allowsStream(sample))
    XCTAssertFalse(hosts(debug: true).allowsStream(sample))
  }

  func testCatalogFilesMustBeHTTPSOnTheCatalogHost() {
    let hosts = hosts()
    XCTAssertTrue(hosts.allowsCatalogFile(url("https://data.example.org/v1/images/a.jpg")))
    XCTAssertTrue(hosts.allowsCatalogFile(url("https://DATA.example.org/v1/launches/a.json")))
    XCTAssertFalse(hosts.allowsCatalogFile(url("https://other.example.org/v1/images/a.jpg")))
    XCTAssertFalse(hosts.allowsCatalogFile(url("https://data.example.org.evil.test/a.jpg")))
    XCTAssertFalse(hosts.allowsCatalogFile(url("https://evildata.example.org/a.jpg")))
    XCTAssertFalse(hosts.allowsCatalogFile(url("http://data.example.org/v1/images/a.jpg")))
  }

  func testCatalogHostIsNotAStreamHost() {
    XCTAssertFalse(hosts().allowsStream(url("https://data.example.org/v1/master.m3u8")))
  }

  func testLocalHTTPPassesInDebugOnly() {
    let stream = url("http://127.0.0.1:8791/media/a/master.m3u8")
    let picture = url("http://127.0.0.1:8791/v1/images/a.jpg")
    let secure = url("https://127.0.0.1:8791/v1/images/a.jpg")
    let debug = hosts(local, debug: true)
    XCTAssertTrue(debug.allowsStream(stream))
    XCTAssertTrue(debug.allowsCatalogFile(picture))
    XCTAssertTrue(debug.allowsStream(secure))
    XCTAssertTrue(debug.allowsCatalogFile(secure))
    let release = hosts(local, debug: false)
    XCTAssertFalse(release.allowsStream(stream))
    XCTAssertFalse(release.allowsCatalogFile(picture))
  }

  func testLocalHTTPOpensOnlyTheManifestsOwnHost() {
    let debug = hosts(local, debug: true)
    XCTAssertFalse(debug.allowsStream(url("http://192.168.1.5:8791/media/a.m3u8")))
    XCTAssertFalse(debug.allowsStream(url("http://127.0.0.1.example.com/a.m3u8")))
    XCTAssertFalse(debug.allowsCatalogFile(url("http://example.com/a.jpg")))
  }

  func testDebugDoesNotOpenAnythingForAnHTTPSManifest() {
    let debug = hosts(debug: true)
    XCTAssertFalse(debug.allowsStream(url("http://data.example.org/a.m3u8")))
    XCTAssertFalse(debug.allowsCatalogFile(url("http://data.example.org/a.jpg")))
  }

  func testEncodedCharactersCannotHideAnotherHostBehindAnAllowedSuffix() {
    let hosts = hosts()
    for bad in [
      "https://evil.com%2F.video.pscp.tv/a.m3u8",
      "https://evil.com%00.video.pscp.tv/a.m3u8",
      "https://evil.com%23.video.pscp.tv/a.m3u8",
      "https://evil.com%3F.video.pscp.tv/a.m3u8",
      "https://evil.com%40.video.pscp.tv/a.m3u8",
      "https://evil.com%5C.video.pscp.tv/a.m3u8",
      "https://video.pscp.tv%2eexample.com/a.m3u8",
      "https://video%2epscp.tv/a.m3u8",
    ] {
      guard let candidate = URL(string: bad) else { continue }
      XCTAssertFalse(hosts.allowsStream(candidate), bad)
    }
    let files = URL(string: "https://data.example.org%2F.data.example.org/v1/a.jpg")
    XCTAssertFalse(files.map(hosts.allowsCatalogFile) ?? false)
  }

  func testFilesMustBeOnTheExactCatalogHostAndPort() {
    let hosts = hosts()
    XCTAssertFalse(hosts.allowsCatalogFile(url("https://cdn.data.example.org/v1/images/a.jpg")))
    XCTAssertFalse(hosts.allowsCatalogFile(url("https://data.example.org:8443/v1/images/a.jpg")))
    XCTAssertTrue(hosts.allowsCatalogFile(url("https://data.example.org:443/v1/images/a.jpg")))
    let custom = StreamHosts(
      catalogURL: url("https://data.example.org:8443/v1/catalog.json"), isDebug: false, allowsSampleStreams: false
    )
    XCTAssertTrue(custom.allowsCatalogFile(url("https://data.example.org:8443/v1/images/a.jpg")))
    XCTAssertFalse(custom.allowsCatalogFile(url("https://data.example.org/v1/images/a.jpg")))
  }

  func testStreamsMustUseTheDefaultPort() {
    let hosts = hosts()
    XCTAssertTrue(hosts.allowsStream(url("https://video.pscp.tv:443/a.m3u8")))
    XCTAssertFalse(hosts.allowsStream(url("https://video.pscp.tv:8443/a.m3u8")))
    XCTAssertFalse(hosts.allowsStream(url("https://video.twimg.com:22/a.m3u8")))
  }

  func testLocalAddressesNeedTheManifestsExactHostAndPort() {
    let debug = hosts(local, debug: true)
    XCTAssertFalse(debug.allowsStream(url("http://127.0.0.1:9999/media/a.m3u8")))
    XCTAssertFalse(debug.allowsCatalogFile(url("http://127.0.0.1/v1/images/a.jpg")))
    XCTAssertTrue(debug.allowsCatalogFile(url("http://127.0.0.1:8791/v1/images/a.jpg")))
  }
}
