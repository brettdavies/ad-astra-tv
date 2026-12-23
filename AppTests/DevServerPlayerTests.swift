import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import AVFoundation
import XCTest

@MainActor
final class DevServerPlayerTests: XCTestCase {
  private var address = URL(filePath: "/")
  private var hosts: StreamHosts?

  override func setUp() async throws {
    guard let value = ProcessInfo.processInfo.environment["DEVSERVER"], let url = URL(string: value) else {
      throw XCTSkip("Set TEST_RUNNER_DEVSERVER to the dev server's address, such as http://127.0.0.1:8791.")
    }
    address = url
    try await control(["scenario": "one-live"])
  }

  private func eventually(_ condition: @MainActor () -> Bool) async -> Bool {
    for _ in 0 ..< 10 where await waitUntil(condition) { return true }
    return false
  }

  private func control(_ body: [String: String]) async throws {
    var request = URLRequest(url: address.appending(path: "control"))
    request.httpMethod = "POST"
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    let (_, response) = try await URLSession.shared.data(for: request)
    XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
  }

  private func videos() async throws -> [Video] {
    let manifest = address.appending(path: "v1/catalog.json").absoluteString
    let location = try CatalogLocation(address: manifest)
    hosts = location.streamHosts(isDebug: true)
    let store = CatalogStore(
      location: location, isDebug: true, fetcher: URLSessionFetcher(), time: CorrectedTime(base: SystemTime()),
      reachability: StubReachability(), folder: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    )
    store.start()
    defer { store.stop() }
    let loaded = await eventually { if case .ready = store.state { true } else { false } }
    guard loaded, case let .ready(catalog, _) = store.state else {
      XCTFail("the dev server's catalog did not load")
      return []
    }
    return catalog.videos
  }

  private func makePlayer() -> StreamPlayer {
    let player = StreamPlayer(hosts: hosts)
    addTeardownBlock { @MainActor in player.close() }
    return player
  }

  func testARecordingPlays() async throws {
    let all = try await videos()
    let video = try XCTUnwrap(all.first { !$0.isLive && $0.streamURL != nil })
    let player = makePlayer()
    try player.load(XCTUnwrap(video.streamURL), isLive: false)
    player.play()
    let moved = await eventually { player.position > 1 }
    XCTAssertTrue(moved)
    XCTAssertNotNil(player.duration)
  }

  func testALiveStreamPlaysWithADateAndNoDuration() async throws {
    let all = try await videos()
    let video = try XCTUnwrap(all.first { $0.isLive && $0.streamURL != nil })
    let player = makePlayer()
    try player.load(XCTUnwrap(video.streamURL), isLive: true)
    player.play()
    let moved = await eventually { player.position > 1 }
    XCTAssertTrue(moved)
    XCTAssertNil(player.duration)
    XCTAssertNotNil(player.currentDate)
    XCTAssertNotNil(player.seekableRange)
  }

  func testACaptionedStreamPlaysAndItsAccessLogNamesTheVideosPlaylistNotTheCaptionedOne() async throws {
    try await control(["scenario": "extras"])
    let all = try await videos()
    let video = try XCTUnwrap(all.first { $0.captionedStreamURL != nil })
    let player = makePlayer()
    try player.load(XCTUnwrap(video.captionedStreamURL), isLive: false)
    player.play()
    let moved = await eventually { player.position > 1 }
    XCTAssertTrue(moved)
    let addresses = player.avPlayer.currentItem?.accessLog()?.events.compactMap(\.uri) ?? []
    print("ACCESSLOG \(addresses)")
    XCTAssertFalse(addresses.isEmpty, "the access log named no address")
    XCTAssertTrue(
      addresses.allSatisfy { !$0.contains("/captions/") },
      "the access log named the captioned playlist: \(addresses)"
    )
  }

  func testARedirectToAnotherHostClosesThePlayer() async throws {
    let all = try await videos()
    let video = try XCTUnwrap(all.first { $0.isLive && $0.streamURL != nil })
    try await control(["redirect": video.id])
    let player = makePlayer()
    let log = EventLog(player.events())
    try player.load(XCTUnwrap(video.streamURL), isLive: true)
    let finished = await eventually { log.isFinished }
    XCTAssertTrue(finished)
    XCTAssertTrue(player.isClosed)
    XCTAssertTrue(log.events.contains(.failed(StreamPlayer.redirectFailure)))
    try await control(["restore": video.id])
  }
}
