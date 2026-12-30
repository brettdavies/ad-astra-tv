import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import AVFoundation
import Network
import XCTest

@MainActor
final class DevServerPlayerTests: XCTestCase {
  private var address = URL(filePath: "/")
  private var hosts: StreamHosts?
  private let rounds = 10

  override func setUp() async throws {
    guard let value = ProcessInfo.processInfo.environment["DEVSERVER"], let url = URL(string: value) else {
      throw XCTSkip("Set TEST_RUNNER_DEVSERVER to the dev server's address, such as http://127.0.0.1:8791.")
    }
    address = url
    try await control(["scenario": "one-live"])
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
    let loaded = await eventually(rounds: rounds) { if case .ready = store.state { true } else { false } }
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

  private func recording() async throws -> Video {
    let all = try await videos()
    return try XCTUnwrap(all.first { !$0.isLive && $0.streamURL != nil })
  }

  private func fails(_ log: EventLog) async -> Bool {
    await eventually(rounds: rounds) { log.events.contains { if case .failed = $0 { true } else { false } } }
  }

  func testWithAFixedPointThePlayerStillGivesTheRecordingsOwnDate() async throws {
    let video = try await recording()
    let player = makePlayer()
    let log = EventLog(player.events())
    let fixed = FixedPoint(date: video.date.addingTimeInterval(30), clock: 0)
    try player.load(XCTUnwrap(video.streamURL), isLive: false, fixedPoint: fixed)
    let ready = await eventually(rounds: rounds) { log.events.contains(.ready) }
    XCTAssertTrue(ready, "not ready: \(log.events)")
    XCTAssertEqual(try XCTUnwrap(player.clockZero), 30, accuracy: 0.01)

    let landed = await player.seek(to: 12, tolerance: 0)
    XCTAssertTrue(landed)
    let date = try XCTUnwrap(player.currentDate)
    XCTAssertEqual(date.timeIntervalSince(video.date), 12, accuracy: 0.1)
  }

  /// The video's own playlist with its dates taken out, which the development server does not make.
  private func undated(_ address: URL) async throws -> String {
    let list = address.deletingLastPathComponent().appending(path: "video.m3u8")
    let (data, _) = try await URLSession.shared.data(from: list)
    return try XCTUnwrap(String(bytes: data, encoding: .utf8)).split(separator: "\n")
      .filter { !$0.hasPrefix("#EXT-X-PROGRAM-DATE-TIME:") }
      .map { $0.hasPrefix("#") ? String($0) : list.deletingLastPathComponent().appending(path: String($0)).absoluteString }
      .joined(separator: "\n")
  }

  private func serve(_ playlist: String) async throws -> URL {
    let listener = try NWListener(using: .tcp)
    let head = "HTTP/1.1 200 OK\r\nContent-Length: \(playlist.utf8.count)\r\nConnection: close\r\n\r\n"
    let answer = Data((head + playlist).utf8)
    listener.newConnectionHandler = { connection in
      connection.start(queue: .global())
      connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { _, _, _, _ in
        connection.send(content: answer, completion: .contentProcessed { _ in connection.cancel() })
      }
    }
    listener.start(queue: .global())
    addTeardownBlock { listener.cancel() }
    let listening = await eventually { (listener.port?.rawValue ?? 0) > 0 }
    XCTAssertTrue(listening)
    return try XCTUnwrap(URL(string: "http://127.0.0.1:\(XCTUnwrap(listener.port).rawValue)/video.m3u8"))
  }

  func testAPlaylistWithoutDatesFailsALoadWithAFixedPoint() async throws {
    let video = try await recording()
    let list = try await serve(undated(XCTUnwrap(video.streamURL)))
    let player = StreamPlayer(hosts: nil)
    addTeardownBlock { @MainActor in player.close() }
    let log = EventLog(player.events())
    player.load(list, isLive: false, fixedPoint: FixedPoint(date: video.date, clock: 0))
    let failed = await fails(log)
    XCTAssertTrue(failed, "the load did not fail: \(log.events)")
  }

  func testAPlaylistSentToAForbiddenHostFailsALoadWithAFixedPoint() async throws {
    let video = try await recording()
    try await control(["redirect": video.id])
    let player = makePlayer()
    let log = EventLog(player.events())
    try player.load(XCTUnwrap(video.streamURL), isLive: false, fixedPoint: FixedPoint(date: video.date, clock: 0))
    let failed = await fails(log)
    XCTAssertTrue(failed, "the load did not fail: \(log.events)")
    XCTAssertFalse(log.events.contains(.ready))
    XCTAssertTrue(log.events.contains(.failed(StreamPlayer.redirectFailure)), "not reported as a redirect: \(log.events)")
  }

  func testThreePlayersStayInStepThroughAPauseAndAJump() async throws {
    // The simulator's coordinator stops passing moves to the other members once the process has played other videos.
    try XCTSkipUnless(
      ProcessInfo.processInfo.environment["REAL_GROUP"] != nil, "run this test alone, with TEST_RUNNER_REAL_GROUP=1"
    )
    let recordings = try await videos().filter { !$0.isLive && $0.streamURL != nil }
    let video = try XCTUnwrap(recordings.first)
    let group = PlayGroup()
    let players = [makePlayer(), makePlayer(), makePlayer()]
    for player in players {
      player.isMuted = true
      try player.load(XCTUnwrap(video.streamURL), isLive: false, fixedPoint: FixedPoint(date: video.date, clock: 0))
      group.add(player)
    }
    let ready = await eventually(rounds: rounds) { players.allSatisfy(\.isReady) }
    XCTAssertTrue(ready, "not ready")

    func inStep(beyond clock: Double) async -> Bool {
      await eventually(rounds: rounds) {
        players.allSatisfy { $0.state == .playing && $0.wantsToPlay } && (group.spread ?? 1) <= PlayGroup.stepSeconds
          && (group.clock ?? 0) > clock
      }
    }
    func told() -> String {
      players.map { player in
        "\(player.position) \(player.state) wants \(player.wantsToPlay) rate \(player.avPlayer.rate) "
          + "status \(player.avPlayer.timeControlStatus.rawValue) \(player.avPlayer.reasonForWaitingToPlay?.rawValue ?? "-") "
          + "suspended \(player.avPlayer.playbackCoordinator.suspensionReasons.map(\.rawValue))"
      }.joined(separator: " | ") + " connected \(group.medium.connectedPlaybackCoordinators.count)"
    }

    group.seek(to: 30)
    await group.arrive(at: 30, time: SystemTime())
    group.play()
    let started = await inStep(beyond: 31)
    XCTAssertTrue(started, "after the start: \(told())")

    group.pause()
    let stopped = await eventually(rounds: rounds) {
      players.allSatisfy { !$0.wantsToPlay && $0.avPlayer.rate == 0 }
    }
    XCTAssertTrue(stopped, "after the pause: \(told())")
    group.play()
    let resumed = await inStep(beyond: 32)
    XCTAssertTrue(resumed, "after play: \(told())")

    group.seek(to: 90)
    let jumped = await inStep(beyond: 90)
    XCTAssertTrue(jumped, "after the jump: \(told())")
  }

  func testARecordingPlays() async throws {
    let all = try await videos()
    let video = try XCTUnwrap(all.first { !$0.isLive && $0.streamURL != nil })
    let player = makePlayer()
    try player.load(XCTUnwrap(video.streamURL), isLive: false)
    player.play()
    let moved = await eventually(rounds: rounds) { player.position > 1 }
    XCTAssertTrue(moved)
    XCTAssertNotNil(player.duration)
  }

  func testALiveStreamPlaysWithADateAndNoDuration() async throws {
    let all = try await videos()
    let video = try XCTUnwrap(all.first { $0.isLive && $0.streamURL != nil })
    let player = makePlayer()
    try player.load(XCTUnwrap(video.streamURL), isLive: true)
    player.play()
    let moved = await eventually(rounds: rounds) { player.position > 1 }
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
    let moved = await eventually(rounds: rounds) { player.position > 1 }
    XCTAssertTrue(moved)
    let addresses = player.avPlayer.currentItem?.accessLog()?.events.compactMap(\.uri) ?? []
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
    let finished = await eventually(rounds: rounds) { log.isFinished }
    XCTAssertTrue(finished)
    XCTAssertTrue(player.isClosed)
    XCTAssertTrue(log.events.contains(.failed(StreamPlayer.redirectFailure)))
    try await control(["restore": video.id])
  }
}
