import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class PlaybackReconnectCasesTests: XCTestCase {
  private let liveStream = PlaybackManifest.address("live")

  private func liveEntry(_ state: String, stream: String? = nil) -> PlaybackManifest.Entry {
    PlaybackManifest.Entry(id: "live", state: state, stream: stream ?? liveStream)
  }

  private func catalogLive() async throws -> PlaybackFixture {
    let fixture = try PlaybackFixture.make(video: .live, featureTypes: [Reconnecting.self], test: self)
    await fixture.publish([liveEntry("live")], started: false)
    fixture.startAndAttach()
    fixture.player.send(.firstFrame)
    await fixture.tick()
    return fixture
  }

  private func leftSayingItEnded(_ fixture: PlaybackFixture) -> Bool {
    guard case .leavePlayer(alert: .hasEnded) = fixture.requests.requests.last else { return false }
    return fixture.requests.leaves == 1
  }

  private func leftWithTheAlert(_ fixture: PlaybackFixture) -> Bool {
    guard case let .leavePlayer(alert: .couldNotReconnect(video)) = fixture.requests.requests.last else { return false }
    return video.id == "live" && fixture.requests.leaves == 1
  }

  func testAViewerPausedForAMinuteIsNotReconnectedAndIsBehindByIt() async throws {
    let fixture = try PlaybackFixture.make(
      video: .live, options: WatchOptions(showsOffer: false), featureTypes: [LiveOffer.self, Reconnecting.self],
      test: self
    )
    fixture.startAndAttach()
    fixture.player.seekableRange = 0 ... 600
    fixture.player.position = 600
    fixture.player.send(.firstFrame)
    await fixture.tick()
    fixture.player.pause()
    fixture.player.seekableRange = 0 ... 660
    await fixture.tick(60)
    XCTAssertEqual(fixture.panelLines.first, "1 min behind")
    XCTAssertTrue(fixture.made.all.isEmpty)
    XCTAssertTrue(fixture.requests.requests.isEmpty)
  }

  func testTheNextTryUsesTheAddressTheCatalogHasNow() async throws {
    let fixture = try await catalogLive()
    fixture.player.fail("down")
    let first = await fixture.candidate(1)
    XCTAssertEqual(first.loaded?.url.absoluteString, liveStream)
    let moved = PlaybackManifest.address("moved")
    await fixture.publish([liveEntry("live", stream: moved)], started: true)
    first.send(.failed("down"))
    await fixture.tick(5)
    let second = await fixture.candidate(2)
    XCTAssertEqual(second.loaded?.url.absoluteString, moved)
  }

  func testTheCatalogSayingEndedDuringADropStopsTheTriesAndLeaves() async throws {
    let fixture = try await catalogLive()
    fixture.fetcher.reply(.file(PlaybackManifest.data([liveEntry("ended")], now: fixture.time.now)))
    fixture.player.fail("down")
    _ = await waitUntil { fixture.requests.leaves > 0 }
    await fixture.tick(6)
    XCTAssertTrue(leftSayingItEnded(fixture))
    XCTAssertTrue(fixture.made.all.isEmpty)
  }

  func testTheCatalogSayingEndedAfterATryHasOpenedStopsTheTriesAndLeaves() async throws {
    let fixture = try await catalogLive()
    fixture.player.fail("down")
    let first = await fixture.candidate(1)
    XCTAssertEqual(fixture.requests.leaves, 0)
    await fixture.publish([liveEntry("ended")], started: true)
    _ = await waitUntil { fixture.requests.leaves > 0 }
    XCTAssertTrue(leftSayingItEnded(fixture))
    XCTAssertTrue(first.isClosed)
    XCTAssertEqual(fixture.made.all.count, 1)
  }

  func testARemovalDuringADropStopsTheTriesAndLeavesWithTheAlert() async throws {
    let fixture = try await catalogLive()
    fixture.player.fail("down")
    let first = await fixture.candidate(1)
    await fixture.publish([], started: true)
    _ = await waitUntil { fixture.requests.leaves > 0 }
    await fixture.tick(6)
    XCTAssertTrue(leftWithTheAlert(fixture))
    XCTAssertTrue(first.isClosed)
    XCTAssertEqual(fixture.made.all.count, 1)
  }

  func testADropAfterARemovalLeavesWithTheAlertAndOpensNoPlayer() async throws {
    let fixture = try await catalogLive()
    await fixture.publish([], started: true)
    XCTAssertEqual(fixture.requests.leaves, 0)
    fixture.player.fail("down")
    _ = await waitUntil { fixture.requests.leaves > 0 }
    await fixture.tick(6)
    XCTAssertTrue(leftWithTheAlert(fixture))
    XCTAssertTrue(fixture.made.all.isEmpty)
  }

  func testARemovedEventWhilePlayingChangesNothing() async throws {
    let fixture = try await catalogLive()
    await fixture.publish([], started: true)
    await fixture.tick(3)
    XCTAssertTrue(fixture.requests.requests.isEmpty)
    XCTAssertFalse(fixture.overlayShown)
    XCTAssertTrue(fixture.made.all.isEmpty)
  }

  func testPlaybackStoppingAfterTheCatalogSaidEndedLeaves() async throws {
    let fixture = try await catalogLive()
    await fixture.publish([liveEntry("ended")], started: true)
    XCTAssertEqual(fixture.requests.leaves, 0)
    fixture.player.state = .waiting
    await fixture.tick()
    XCTAssertTrue(leftSayingItEnded(fixture))
  }

  func testAViewerBehindPlaysOnToTheEndBeforeLeaving() async throws {
    let fixture = try await catalogLive()
    fixture.player.seekableRange = 0 ... 720
    fixture.player.position = 100
    await fixture.publish([liveEntry("ended")], started: true)
    fixture.player.state = .waiting
    await fixture.tick(3)
    XCTAssertEqual(fixture.requests.leaves, 0)
    fixture.player.send(.ended)
    await settle()
    XCTAssertTrue(leftSayingItEnded(fixture))
  }

  func testReachingTheEndOfThePlaylistLeaves() async throws {
    let fixture = try PlaybackFixture.make(featureTypes: [Reconnecting.self], test: self)
    fixture.startAndAttach()
    fixture.player.send(.ended)
    await settle()
    guard case .leavePlayer(alert: nil)? = fixture.requests.requests.last else { return XCTFail("it did not just leave") }
  }

  func testABorrowedPlayerThatFailsReconnectsAndTheLenderIsToldOfTheSwap() async throws {
    let lender = RecordingLender()
    let player = FakePlayer()
    player.play()
    let fixture = try PlaybackFixture.make(
      lender: lender, featureTypes: [Reconnecting.self, PlaybackFailure.self], player: player, test: self
    )
    fixture.startAndAttach()
    player.send(.failed("down"))
    let candidate = await fixture.candidateReady()
    XCTAssertEqual(lender.swaps.count, 1)
    XCTAssertFalse(player.isClosed)
    XCTAssertTrue(fixture.model.player === candidate)
    XCTAssertTrue(fixture.requests.requests.isEmpty)
  }

  func testARecordingResumesAtTheSameSecondOnTheAddressItHad() async throws {
    let fixture = try PlaybackFixture.make(video: .captioned, featureTypes: [Reconnecting.self], test: self)
    fixture.startAndAttach()
    fixture.player.duration = 600
    fixture.player.send(.firstFrame)
    fixture.player.position = 120
    await fixture.tick()
    fixture.player.fail("down")
    let candidate = await fixture.candidateReady()
    XCTAssertEqual(candidate.loaded?.url, Video.captioned.captionedStreamURL)
    XCTAssertEqual(candidate.seekTargets, [120])
  }

  func testAStreamTheRedirectCheckClosedResumesAtTheSameSecondOnThePlainAddress() async throws {
    let fixture = try PlaybackFixture.make(video: .captioned, featureTypes: [Reconnecting.self], test: self)
    fixture.startAndAttach()
    fixture.player.duration = 600
    fixture.player.send(.firstFrame)
    fixture.player.position = 120
    await fixture.tick()
    fixture.player.send(.failed(StreamPlayer.redirectFailure))
    let candidate = await fixture.candidateReady()
    XCTAssertEqual(candidate.loaded?.url, Video.captioned.streamURL)
    XCTAssertEqual(candidate.seekTargets, [120])
  }

  func testAPlainStreamTheRedirectCheckClosedEndsTheTriesWithTheAlert() async throws {
    let fixture = try PlaybackFixture.make(video: .captioned, featureTypes: [Reconnecting.self], test: self)
    fixture.startAndAttach()
    fixture.player.duration = 600
    fixture.player.send(.firstFrame)
    fixture.player.position = 120
    await fixture.tick()
    fixture.player.send(.failed(StreamPlayer.redirectFailure))
    let plain = await fixture.candidate()
    plain.send(.failed(StreamPlayer.redirectFailure))
    await fixture.tick(5)
    _ = await waitUntil { fixture.requests.leaves > 0 }
    XCTAssertEqual(fixture.requests.leaves, 1)
    guard case let .leavePlayer(alert: .couldNotReconnect(video)) = try XCTUnwrap(fixture.requests.requests.last) else {
      return XCTFail("no alert for the closed address")
    }
    XCTAssertEqual(video.id, "captioned")
    XCTAssertEqual(fixture.made.all.count, 1)
    assertNoPlayerLeaked(fixture)
  }

  func testARecordingThatNeverStartedIsLeftToTheFailureScreen() async throws {
    let fixture = try PlaybackFixture.make(featureTypes: [Reconnecting.self], test: self)
    fixture.startAndAttach()
    fixture.player.send(.failed("never"))
    await fixture.tick(6)
    XCTAssertTrue(fixture.made.all.isEmpty)
    XCTAssertFalse(fixture.overlayShown)
  }

  func testAViewerBehindWhenTheStreamDroppedReturnsToTheSameDate() async throws {
    let origin = Date(timeIntervalSince1970: 1_799_990_000)
    let fixture = try PlaybackFixture.make(video: .live, featureTypes: [Reconnecting.self], test: self)
    fixture.made.configure = { $0.dateOrigin = origin }
    fixture.player.dateOrigin = origin
    fixture.startAndAttach()
    fixture.player.seekableRange = 0 ... 720
    fixture.player.position = 300
    fixture.player.send(.firstFrame)
    await fixture.tick()
    fixture.player.fail("down")
    let candidate = await fixture.candidateReady()
    XCTAssertEqual(candidate.dateTargets, [origin.addingTimeInterval(300)])
  }

  func testAViewerAtTheEdgeWhenTheStreamDroppedJumpsNowhere() async throws {
    let fixture = try PlaybackFixture.make(video: .live, featureTypes: [Reconnecting.self], test: self)
    fixture.player.dateOrigin = Date(timeIntervalSince1970: 1_799_990_000)
    fixture.startAndAttach()
    fixture.player.seekableRange = 0 ... 720
    fixture.player.position = 715
    fixture.player.send(.firstFrame)
    await fixture.tick()
    fixture.player.fail("down")
    let candidate = await fixture.candidateReady()
    XCTAssertTrue(candidate.dateTargets.isEmpty)
    XCTAssertTrue(candidate.seekTargets.isEmpty)
  }

  func testARecordingThatDropsBeforeTheAppGoesAwayComesBackPaused() async throws {
    let fixture = try PlaybackFixture.make(featureTypes: [Reconnecting.self], test: self)
    fixture.startAndAttach()
    fixture.player.send(.firstFrame)
    await fixture.tick()
    fixture.player.fail("down")
    await settle()
    fixture.model.scenePhaseChanged(.background)
    fixture.model.scenePhaseChanged(.active)

    let candidate = await fixture.candidateReady(fixture.made.all.count + 1)

    XCTAssertTrue(fixture.model.player === candidate, "the video did not come back")
    XCTAssertFalse(candidate.wantsToPlay, "the video plays by itself")
  }
}
