import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class PlaybackReconnectTests: XCTestCase {
  private let reason = "reconnecting.live"

  private func playingLive(features: [any PlayerFeature.Type] = [Reconnecting.self]) async throws -> PlaybackFixture {
    let fixture = try PlaybackFixture.make(video: .live, featureTypes: features, test: self)
    fixture.startAndAttach()
    fixture.player.send(.firstFrame)
    await fixture.tick()
    return fixture
  }

  private var holdsWake: Bool { WakeLock.shared.reasons.contains(reason) }

  func testAFailedItemOpensASecondPlayerAndTheDropEndsAtItsFirstFrame() async throws {
    let fixture = try await playingLive()
    fixture.player.fail("down")
    await settle()
    XCTAssertTrue(fixture.overlayShown)
    XCTAssertTrue(fixture.model.hidesBar, "the bar showed the start of the video as the viewer's place")
    XCTAssertTrue(holdsWake)

    let candidate = await fixture.candidate()
    XCTAssertEqual(candidate.loaded?.url, Video.live.streamURL)
    XCTAssertEqual(candidate.loaded?.isLive, true)
    XCTAssertTrue(candidate.isMuted)
    XCTAssertFalse(candidate.wantsToPlay)
    XCTAssertTrue(fixture.model.player === fixture.player)

    candidate.send(.ready)
    await settle()
    XCTAssertTrue(fixture.model.player === candidate)
    XCTAssertTrue(fixture.player.isClosed)
    XCTAssertTrue(candidate.wantsToPlay)
    XCTAssertTrue(fixture.overlayShown, "the drop ended at the swap, not at the first frame")
    XCTAssertTrue(fixture.model.hidesBar)
    XCTAssertTrue(holdsWake)

    candidate.send(.firstFrame)
    await settle()
    XCTAssertFalse(fixture.overlayShown)
    XCTAssertFalse(fixture.model.hidesBar)
    XCTAssertFalse(holdsWake)
    XCTAssertEqual(fixture.made.open, 1)
    assertNoPlayerLeaked(fixture)
  }

  func testTenSecondsOfWaitingIsADropAndNineAreNot() async throws {
    let fixture = try await playingLive()
    fixture.player.state = .waiting
    await fixture.tick(9)
    XCTAssertTrue(fixture.made.all.isEmpty)
    XCTAssertFalse(fixture.model.hidesBar)
    await fixture.tick()
    XCTAssertTrue(fixture.model.hidesBar, "the player's bar and spinner show over Reconnecting")
    _ = await waitUntil { fixture.made.all.count == 1 }
    XCTAssertEqual(fixture.made.all.count, 1)
    XCTAssertTrue(fixture.overlayShown)
  }

  func testTheLaunchSettingCountsEachTickAsSeveralSeconds() async throws {
    let normal = Reconnecting.speed
    Reconnecting.speed = 6
    addTeardownBlock { Reconnecting.speed = normal }
    let fixture = try await playingLive()
    fixture.player.state = .waiting
    await fixture.tick()
    XCTAssertTrue(fixture.made.all.isEmpty, "six seconds counted as ten")
    await fixture.tick()
    _ = await waitUntil { fixture.made.all.count == 1 }
    XCTAssertEqual(fixture.made.all.count, 1, "twelve seconds did not count as a drop")
  }

  func testTheLaunchSettingLeavesTheFirstLoadAlone() async throws {
    let normal = Reconnecting.speed
    Reconnecting.speed = 6
    addTeardownBlock { Reconnecting.speed = normal }
    let fixture = try PlaybackFixture.make(video: .live, featureTypes: [Reconnecting.self], test: self)
    fixture.startAndAttach()
    fixture.player.state = .waiting
    await fixture.tick(2)
    XCTAssertTrue(fixture.made.all.isEmpty, "the first load counted as a drop")
  }

  func testTheLaunchSettingBringsTheCoverAtTenTicks() async throws {
    let normal = Reconnecting.speed
    Reconnecting.speed = 6
    addTeardownBlock { Reconnecting.speed = normal }
    let fixture = try await playingLive()
    fixture.player.fail("down")
    await fixture.tick(9)
    XCTAssertFalse(fixture.coverShown, "the cover came before sixty seconds")
    await fixture.tick()
    XCTAssertTrue(fixture.coverShown, "sixty seconds did not bring the cover")
  }

  func testAUserMoveRestartsTheTenSeconds() async throws {
    let fixture = try await playingLive()
    fixture.player.state = .waiting
    await fixture.tick(9)
    fixture.model.userMoved(to: 5)
    await fixture.tick(9)
    XCTAssertTrue(fixture.made.all.isEmpty)
    await fixture.tick()
    _ = await waitUntil { fixture.made.all.count == 1 }
    XCTAssertEqual(fixture.made.all.count, 1)
  }

  func testTriesRunEveryFiveSecondsForAMinuteThenEveryFifteenAndTheLongScreenComesAtSixty() async throws {
    let fixture = try await playingLive()
    fixture.player.fail("down")
    for expected in 1 ... 12 {
      let candidate = await fixture.candidate(expected)
      XCTAssertEqual(fixture.made.all.count, expected)
      candidate.send(.failed("down"))
      await fixture.tick(4)
      XCTAssertEqual(fixture.made.all.count, expected, "a try came early")
      XCTAssertFalse(fixture.coverShown)
      await fixture.tick()
    }
    XCTAssertEqual(fixture.made.all.count, 13)
    XCTAssertTrue(fixture.coverShown)
    XCTAssertFalse(fixture.overlayShown)
    try XCTUnwrap(fixture.made.last).send(.failed("down"))
    await fixture.tick(14)
    XCTAssertEqual(fixture.made.all.count, 13)
    await fixture.tick()
    XCTAssertEqual(fixture.made.all.count, 14)
    try XCTUnwrap(fixture.made.last).send(.failed("down"))
    await settle()
    assertNoPlayerLeaked(fixture)
  }

  func testATryStillLoadingIsKeptUntilTwentySeconds() async throws {
    let fixture = try await playingLive()
    fixture.player.fail("down")
    let first = await fixture.candidate()
    await fixture.tick(15)
    XCTAssertEqual(fixture.made.all.count, 1)
    XCTAssertFalse(first.isClosed)
    await fixture.tick(5)
    XCTAssertEqual(fixture.made.all.count, 2)
    XCTAssertTrue(first.isClosed)
  }

  func testASecondFailureOfTheSameItemDoesNotRestartTheDrop() async throws {
    let fixture = try await playingLive()
    fixture.player.fail("down")
    let first = await fixture.candidate()
    first.send(.failed("down"))
    await fixture.tick(3)
    fixture.player.send(.failed("down again"))
    await settle()
    XCTAssertEqual(fixture.made.all.count, 1, "a second failure opened a try at once")
    await fixture.tick(2)
    XCTAssertEqual(fixture.made.all.count, 2, "the second try did not come at the fifth second")
  }

  func testItGivesUpAfterAnHourAndLeavesWithTheAlert() async throws {
    let fixture = try await playingLive()
    fixture.player.fail("down")
    await fixture.tick(3599)
    XCTAssertEqual(fixture.requests.leaves, 0)
    await fixture.tick()
    XCTAssertEqual(fixture.requests.leaves, 1)
    guard case let .leavePlayer(alert: .couldNotReconnect(video)) = try XCTUnwrap(fixture.requests.requests.last) else {
      return XCTFail("no alert for the hour")
    }
    XCTAssertEqual(video.id, "live")
    XCTAssertFalse(holdsWake)
    XCTAssertTrue(fixture.made.all.allSatisfy(\.isClosed))
  }

  func testGoingToTheBackgroundStopsTheTriesAndComingBackGoesOn() async throws {
    let fixture = try await playingLive()
    fixture.player.fail("down")
    let first = await fixture.candidate()
    fixture.model.scenePhaseChanged(.background)
    XCTAssertTrue(first.isClosed)
    await fixture.tick(30)
    XCTAssertEqual(fixture.made.all.count, 1)
    fixture.model.scenePhaseChanged(.active)
    await settle()
    XCTAssertEqual(fixture.made.all.count, 2)
  }

  func testTheOldPlayerComingBackByItselfEndsTheDropAndClosesTheTry() async throws {
    let fixture = try await playingLive()
    fixture.player.state = .waiting
    await fixture.tick(10)
    let candidate = await fixture.candidate()
    fixture.player.state = .playing
    fixture.player.send(.state(.playing))
    await settle()
    XCTAssertTrue(candidate.isClosed)
    XCTAssertFalse(fixture.overlayShown)
    XCTAssertFalse(holdsWake)
  }

  func testAViewerWhoHadPausedStaysPausedAndTheDropEndsAtTheSwap() async throws {
    let fixture = try await playingLive()
    fixture.player.pause()
    await fixture.tick()
    fixture.player.fail("down")
    let candidate = await fixture.candidateReady()
    XCTAssertTrue(fixture.model.player === candidate)
    XCTAssertFalse(candidate.wantsToPlay)
    XCTAssertFalse(holdsWake)
  }

  func testTheNewPlayerTakesTheSoundSettingsOfTheOldOne() async throws {
    let fixture = try await playingLive()
    fixture.player.isMuted = false
    fixture.player.volume = 0.4
    fixture.player.fail("down")
    let candidate = await fixture.candidateReady()
    XCTAssertFalse(candidate.isMuted)
    XCTAssertEqual(candidate.volume, 0.4)
  }

  func testClosingDuringATryClosesItsPlayerAndReleasesTheLock() async throws {
    let fixture = try await playingLive()
    fixture.player.fail("down")
    let candidate = await fixture.candidate()
    fixture.model.close()
    XCTAssertTrue(candidate.isClosed)
    XCTAssertFalse(holdsWake)
    assertNoPlayerLeaked(fixture)
  }

  func testEveryReconnectLeavesOneOpenPlayer() async throws {
    let fixture = try await playingLive()
    for round in 1 ... 3 {
      (fixture.model.player as? FakePlayer)?.fail("down")
      let candidate = await fixture.candidateReady(round)
      candidate.send(.firstFrame)
      await settle()
      XCTAssertEqual(fixture.made.open, 1, "round \(round)")
      XCTAssertEqual(fixture.made.all.count, round)
      XCTAssertTrue(fixture.model.player === candidate)
      await fixture.tick(30)
    }
    assertNoPlayerLeaked(fixture)
  }

  func testAStreamThatPlaysAMomentAndFailsAgainWaitsOutTheGap() async throws {
    let fixture = try await playingLive()
    fixture.player.fail("down")
    let first = await fixture.candidateReady()
    first.send(.firstFrame)
    await settle()
    XCTAssertFalse(fixture.overlayShown)
    first.fail("down again")
    await settle()
    XCTAssertEqual(fixture.made.all.count, 1, "it tried again at once")
    XCTAssertTrue(fixture.overlayShown)
    XCTAssertTrue(holdsWake)
    await fixture.tick(5)
    XCTAssertEqual(fixture.made.all.count, 2)
  }
}
