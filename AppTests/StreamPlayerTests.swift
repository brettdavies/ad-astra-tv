import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import AVFoundation
import XCTest

@MainActor
final class Flag {
  var value: Bool

  init(_ value: Bool) {
    self.value = value
  }
}

@MainActor
final class EventLog {
  private(set) var events: [PlaybackEvent] = []
  private(set) var isFinished = false
  private var task: Task<Void, Never>?

  init(_ stream: AsyncStream<PlaybackEvent>) {
    task = Task { [weak self] in
      for await event in stream { self?.events.append(event) }
      self?.isFinished = true
    }
  }

  deinit {
    task?.cancel()
  }
}

@MainActor
final class StreamPlayerTests: XCTestCase {
  private func silentSound(seconds: Int = 60) throws -> URL {
    let rate = 8000
    let byteCount = seconds * rate * 2
    var data = Data()
    func append(_ text: String) { data.append(Data(text.utf8)) }
    func append(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
    func append(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
    append("RIFF")
    append(UInt32(36 + byteCount))
    append("WAVEfmt ")
    append(UInt32(16))
    append(UInt16(1))
    append(UInt16(1))
    append(UInt32(rate))
    append(UInt32(rate * 2))
    append(UInt16(2))
    append(UInt16(16))
    append("data")
    append(UInt32(byteCount))
    data.append(Data(count: byteCount))
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).wav")
    try data.write(to: url)
    addTeardownBlock { try? FileManager.default.removeItem(at: url) }
    return url
  }

  private func makePlayer(hosts: StreamHosts? = nil) -> StreamPlayer {
    let player = StreamPlayer(hosts: hosts)
    addTeardownBlock { @MainActor in player.close() }
    return player
  }

  private func eventually(_ condition: @MainActor () -> Bool) async -> Bool {
    for _ in 0 ..< 5 where await waitUntil(condition) { return true }
    return false
  }

  private func loadAndWaitUntilReady(_ player: StreamPlayer) async throws {
    try player.load(silentSound(), isLive: false)
    let ready = await eventually { player.avPlayer.currentItem?.status == .readyToPlay }
    XCTAssertTrue(ready)
  }

  func testPositionAdvancesWhilePlaying() async throws {
    let player = makePlayer()
    try player.load(silentSound(), isLive: false)
    player.play()
    let moved = await eventually { player.position > 0.5 }
    XCTAssertTrue(moved)
    XCTAssertEqual(player.state, .playing)
    XCTAssertEqual(try XCTUnwrap(player.duration), 60, accuracy: 0.1)
  }

  func testAZeroToleranceSeekLandsOnTheTarget() async throws {
    let player = makePlayer()
    try await loadAndWaitUntilReady(player)
    let landed = await player.seek(to: 30, tolerance: 0)
    XCTAssertTrue(landed)
    XCTAssertEqual(player.position, 30, accuracy: 0.01)
  }

  func testStartDoesNothingWhileWaitingIsOnAndRaisesNothingWhenItIsOff() async throws {
    let player = makePlayer()
    try await loadAndWaitUntilReady(player)

    player.start(at: 5, hostTime: player.hostTime + 0.2)
    try await Task.sleep(for: .milliseconds(500))
    XCTAssertEqual(player.position, 0, accuracy: 0.01)
    XCTAssertEqual(player.state, .paused)

    player.waitsToMinimizeStalling = false
    let prerolled = await player.preroll()
    XCTAssertTrue(prerolled)
    player.start(at: 5, hostTime: player.hostTime + 0.2)
    let moved = await eventually { player.position > 5.2 }
    XCTAssertTrue(moved)
  }

  func testPrerollNeedsAReadyItemAtRateZero() async throws {
    let player = makePlayer()
    let beforeLoad = await player.preroll()
    XCTAssertFalse(beforeLoad)
    try await loadAndWaitUntilReady(player)
    player.play()
    let whilePlaying = await player.preroll()
    XCTAssertFalse(whilePlaying)
  }

  func testAPauseFromThePlayerControlsIsNotAStallEvenWithWaitingOff() async throws {
    let player = makePlayer()
    player.waitsToMinimizeStalling = false
    let log = EventLog(player.events())
    try await loadAndWaitUntilReady(player)
    player.play()
    let moving = await eventually { player.position > 0.3 }
    XCTAssertTrue(moving)

    player.avPlayer.pause()
    try await Task.sleep(for: .milliseconds(800))
    XCTAssertEqual(player.stallCount, 0)
    XCTAssertEqual(player.state, .paused)
    XCTAssertFalse(log.events.contains(.stalled))
  }

  func testAPauseTheSystemMakesIsNotAStallEvenWithWaitingOff() async throws {
    let player = makePlayer()
    player.waitsToMinimizeStalling = false
    try await loadAndWaitUntilReady(player)
    player.play()
    let moving = await eventually { player.position > 0.3 }
    XCTAssertTrue(moving)
    XCTAssertTrue(player.isStallCandidate, "a playing video with waiting off could not stall")

    player.rateChanged(reason: AVPlayer.RateDidChangeReason.audioSessionInterrupted.rawValue)
    XCTAssertFalse(player.isStallCandidate, "a pause the system made counted as a stall")
    player.rateChanged(reason: AVPlayer.RateDidChangeReason.setRateCalled.rawValue)
    XCTAssertTrue(player.isStallCandidate, "asking to play again did not clear the system pause")
    player.rateChanged(reason: AVPlayer.RateDidChangeReason.appBackgrounded.rawValue)
    XCTAssertFalse(player.isStallCandidate, "a pause from backgrounding counted as a stall")
  }

  func testPausingEndsTheWaitingStateAndPlayingAgainReportsTheResume() async throws {
    let player = makePlayer()
    let log = EventLog(player.events())
    try await loadAndWaitUntilReady(player)
    let item = try XCTUnwrap(player.avPlayer.currentItem)

    NotificationCenter.default.post(name: .AVPlayerItemPlaybackStalled, object: item)
    let waiting = await eventually { player.state == .waiting }
    XCTAssertTrue(waiting, "the stall did not put the player in the waiting state")
    let reported = await eventually { log.events.contains(.stalled) }
    XCTAssertTrue(reported, "the stall was not reported")

    player.pause()
    XCTAssertEqual(player.state, .paused, "pausing left the player waiting")

    player.play()
    let resumed = await eventually { log.events.contains(.resumed) }
    XCTAssertTrue(resumed, "playing again did not report the resume")
  }

  func testAFailureToPlayToTheEndKeepsTheCauseTheSystemGave() async throws {
    let player = makePlayer()
    let log = EventLog(player.events())
    try await loadAndWaitUntilReady(player)
    let item = try XCTUnwrap(player.avPlayer.currentItem)
    let cause = NSError(domain: "Test", code: 7, userInfo: [NSLocalizedDescriptionKey: "The network was lost."])

    NotificationCenter.default.post(
      name: .AVPlayerItemFailedToPlayToEndTime, object: item,
      userInfo: [AVPlayerItemFailedToPlayToEndTimeErrorKey: cause]
    )
    let failed = await eventually { log.events.contains(.failed("The network was lost.")) }
    XCTAssertTrue(failed, "the failure lost its cause: \(log.events)")
  }

  func testAnAddressOnTheCatalogHostIsNotWhereAPlayerMayBeSentTo() async throws {
    let hosts = try StreamHosts(
      catalogURL: XCTUnwrap(URL(string: "https://catalog.example/v1/catalog.json")), isDebug: false,
      allowsSampleStreams: false
    )
    let player = makePlayer(hosts: hosts)
    let log = EventLog(player.events())
    try player.load(XCTUnwrap(URL(string: "https://catalog.example/videos/a/captions/master.m3u8")), isLive: false)
    XCTAssertNotNil(player.avPlayer.currentItem)
    XCTAssertTrue(player.check(addresses: ["https://video.pscp.tv/a/video.m3u8"]))
    XCTAssertFalse(player.isClosed)

    XCTAssertFalse(player.check(addresses: ["https://catalog.example/videos/a/captions/en.m3u8"]))
    XCTAssertTrue(player.isClosed)
    let failed = await eventually { log.events.contains(.failed(StreamPlayer.redirectFailure)) }
    XCTAssertTrue(failed, "the catalog host was accepted as a place to be sent to")
  }

  func testClosingLeavesThePlayerPausedBeforeTheEventStreamsEnd() async throws {
    let player = makePlayer()
    let log = EventLog(player.events())
    try player.load(silentSound(), isLive: false)
    player.play()
    let playing = await eventually { player.state == .playing }
    XCTAssertTrue(playing)

    player.close()
    XCTAssertEqual(player.state, .paused)
    let ended = await eventually { log.isFinished }
    XCTAssertTrue(ended)
    XCTAssertEqual(log.events.last, .state(.paused), "the last thing listeners heard was not the pause")
  }

  func testPlayerOpenCountReturnsToItsStartAfterClose() {
    let before = StreamPlayer.openCount
    let player = StreamPlayer(hosts: nil)
    XCTAssertEqual(StreamPlayer.openCount, before + 1)
    player.close()
    XCTAssertEqual(StreamPlayer.openCount, before)
    player.close()
    XCTAssertEqual(StreamPlayer.openCount, before)
  }

  func testClosingEndsEveryEventStreamAndRemovesTheItem() async throws {
    let player = makePlayer()
    try await loadAndWaitUntilReady(player)
    let before = EventLog(player.events())
    player.close()
    XCTAssertNil(player.avPlayer.currentItem)
    let ended = await eventually { before.isFinished }
    XCTAssertTrue(ended)
    let after = EventLog(player.events())
    let alsoEnded = await eventually { after.isFinished }
    XCTAssertTrue(alsoEnded)
  }

  func testAnAddressOffTheListIsRefusedBeforeLoading() async throws {
    let hosts = try StreamHosts(
      catalogURL: XCTUnwrap(URL(string: "https://catalog.example/v1/catalog.json")), isDebug: false,
      allowsSampleStreams: false
    )
    let player = makePlayer(hosts: hosts)
    let log = EventLog(player.events())
    try player.load(XCTUnwrap(URL(string: "https://stranger.example/video.m3u8")), isLive: false)
    XCTAssertNil(player.avPlayer.currentItem)
    let failed = await eventually { log.events.contains { if case .failed = $0 { true } else { false } } }
    XCTAssertTrue(failed)
  }

  func testTheCatalogHostMayServeAStreamAndAnotherHostMayNot() throws {
    let hosts = try StreamHosts(
      catalogURL: XCTUnwrap(URL(string: "https://catalog.example/v1/catalog.json")), isDebug: false,
      allowsSampleStreams: false
    )
    let player = makePlayer(hosts: hosts)
    try player.load(XCTUnwrap(URL(string: "https://catalog.example/captioned/master.m3u8")), isLive: false)
    XCTAssertNotNil(player.avPlayer.currentItem)
    try player.load(XCTUnwrap(URL(string: "https://stranger.example/video.m3u8")), isLive: false)
    XCTAssertNil(player.avPlayer.currentItem, "a refused address left the earlier item loaded")
  }

  func testOnlyTheLoadedPlaylistMayLiveOnTheCatalogHost() throws {
    let hosts = try StreamHosts(
      catalogURL: XCTUnwrap(URL(string: "https://catalog.example/v1/catalog.json")), isDebug: false,
      allowsSampleStreams: false
    )
    let onCatalog = try XCTUnwrap(URL(string: "https://catalog.example/videos/a/captions/master.m3u8"))
    let onVideoHost = try XCTUnwrap(URL(string: "https://video.pscp.tv/a/master.m3u8"))
    let elsewhere = try XCTUnwrap(URL(string: "https://stranger.example/a/master.m3u8"))
    XCTAssertTrue(StreamPlayer.mayLoad(onCatalog, hosts: hosts))
    XCTAssertFalse(StreamPlayer.mayServe(onCatalog, hosts: hosts), "the catalog host was accepted as a redirect target")
    XCTAssertTrue(StreamPlayer.mayLoad(onVideoHost, hosts: hosts))
    XCTAssertTrue(StreamPlayer.mayServe(onVideoHost, hosts: hosts))
    XCTAssertFalse(StreamPlayer.mayLoad(elsewhere, hosts: hosts))
    XCTAssertFalse(StreamPlayer.mayServe(elsewhere, hosts: hosts))
  }

  func testEveryPlayerPausesInTheBackground() {
    let player = makePlayer()
    XCTAssertEqual(player.avPlayer.audiovisualBackgroundPlaybackPolicy, .pauses)
  }

  func testLiveServicesMakeAStreamPlayer() throws {
    let services = try AppServices.live()
    let player = services.makePlayer()
    XCTAssertTrue(player is StreamPlayer)
    player.close()
  }
}

@MainActor
final class PlaybackSessionTests: XCTestCase {
  private func post(
    _ center: NotificationCenter, type: AVAudioSession.InterruptionType, options: AVAudioSession.InterruptionOptions = []
  ) {
    center.post(
      name: AVAudioSession.interruptionNotification, object: nil,
      userInfo: [
        AVAudioSessionInterruptionTypeKey: type.rawValue, AVAudioSessionInterruptionOptionKey: options.rawValue,
      ]
    )
  }

  func testActivatingSetsThePlaybackCategoryAndMovieMode() throws {
    let session = PlaybackSession()
    try session.activate()
    XCTAssertEqual(AVAudioSession.sharedInstance().category, .playback)
    XCTAssertEqual(AVAudioSession.sharedInstance().mode, .moviePlayback)
  }

  func testResumesOnlyAfterAnInterruptionThatBeganWhilePlayingAndWhileTheViewerStillWantsToPlay() async throws {
    let center = NotificationCenter()
    let session = PlaybackSession(center: center)
    let intent = Flag(true)
    var resumed = 0
    var paused = 0
    session.resumeAfterInterruption(
      wantsToPlay: { intent.value }, resume: { resumed += 1 },
      pause: {
        paused += 1
        intent.value = false
      }
    )
    func deliver(_ type: AVAudioSession.InterruptionType, _ options: AVAudioSession.InterruptionOptions = []) async throws {
      post(center, type: type, options: options)
      try await Task.sleep(for: .milliseconds(100))
    }

    try await deliver(.began)
    try await deliver(.ended)
    XCTAssertEqual(resumed, 0, "resumed without the system's say")
    XCTAssertEqual(paused, 1, "an end without the system's say left the request to play set")
    XCTAssertFalse(intent.value)

    intent.value = true
    try await deliver(.began)
    try await deliver(.ended, .shouldResume)
    XCTAssertEqual(resumed, 1, "a video that was playing was not resumed")

    try await deliver(.began)
    intent.value = false
    try await deliver(.ended, .shouldResume)
    XCTAssertEqual(resumed, 1, "a pause made during the interruption was undone")

    try await deliver(.began)
    try await deliver(.ended, .shouldResume)
    XCTAssertEqual(resumed, 1, "resumed a video that was already paused when the interruption began")

    intent.value = true
    try await deliver(.began)
    try await deliver(.began)
    try await deliver(.ended, .shouldResume)
    try await deliver(.ended, .shouldResume)
    XCTAssertEqual(resumed, 2, "two starts and two ends should resume once")

    session.stop()
    try await deliver(.began)
    try await deliver(.ended, .shouldResume)
    XCTAssertEqual(resumed, 2)
  }

  func testShouldResumeReadsTheRawNotificationValues() {
    let ended = AVAudioSession.InterruptionType.ended.rawValue
    let resume = AVAudioSession.InterruptionOptions.shouldResume.rawValue
    XCTAssertTrue(PlaybackSession.shouldResume(type: ended, options: resume))
    XCTAssertFalse(PlaybackSession.shouldResume(type: ended, options: 0))
    XCTAssertFalse(PlaybackSession.shouldResume(type: AVAudioSession.InterruptionType.began.rawValue, options: resume))
    XCTAssertFalse(PlaybackSession.shouldResume(type: nil, options: nil))
  }
}
