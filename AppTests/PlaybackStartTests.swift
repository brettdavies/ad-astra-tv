import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class PlaybackStartTests: XCTestCase {
  private func cannotPlay(_ fixture: PlaybackFixture) -> Bool {
    guard case .leavePlayer(alert: .cannotPlay) = fixture.requests.requests.last else { return false }
    return fixture.requests.leaves == 1
  }

  private func started(
    _ video: Video = .recorded, options: WatchOptions = WatchOptions(), place: Double? = nil,
    lender: (any PlayerLender)? = nil, player: FakePlayer = FakePlayer(),
    features: [any PlayerFeature.Type] = [ResumePlace.self]
  ) throws -> PlaybackFixture {
    let fixture = try PlaybackFixture.make(
      video: video, options: options, lender: lender, featureTypes: features, player: player, test: self
    )
    fixture.player.duration = 600
    if let place { fixture.places.save(place, for: video.id) }
    fixture.startAndAttach()
    return fixture
  }

  func testARecordingThatNeverStartedLeavesWithTheAlertWhenThereIsNoOtherAddress() async throws {
    let fixture = try started(features: [PlaybackFailure.self])
    fixture.player.send(.failed("bad"))
    await settle()
    XCTAssertTrue(cannotPlay(fixture))
    XCTAssertTrue(fixture.made.all.isEmpty)
  }

  func testAFailedCaptionedStreamTriesThePlainAddressOnceThenLeaves() async throws {
    let fixture = try started(.captioned, features: [PlaybackFailure.self])
    XCTAssertEqual(fixture.player.loaded?.url, Video.captioned.captionedStreamURL)
    fixture.player.send(.failed("bad"))
    await settle()
    let plain = try XCTUnwrap(fixture.made.last)
    XCTAssertEqual(fixture.made.all.count, 1)
    XCTAssertTrue(fixture.model.player === plain)
    XCTAssertEqual(plain.loaded?.url, Video.captioned.streamURL)
    XCTAssertTrue(plain.wantsToPlay)
    XCTAssertTrue(fixture.player.isClosed)
    XCTAssertEqual(fixture.requests.leaves, 0)

    plain.send(.failed("bad again"))
    await settle()
    XCTAssertTrue(cannotPlay(fixture))
    XCTAssertEqual(fixture.made.all.count, 1)
  }

  func testARecordingThatPlayedFirstIsNotAFailureHere() async throws {
    let fixture = try started(.captioned, features: [PlaybackFailure.self])
    fixture.player.send(.firstFrame)
    fixture.player.send(.failed("late"))
    await settle()
    XCTAssertTrue(fixture.requests.requests.isEmpty)
    XCTAssertTrue(fixture.made.all.isEmpty)
  }

  func testABroadcastThatNeverStartedIsNotAFailureHere() async throws {
    let fixture = try started(.live, features: [PlaybackFailure.self])
    fixture.player.send(.failed("bad"))
    await settle()
    XCTAssertTrue(fixture.requests.requests.isEmpty)
  }

  func testABorrowedRecordingThatWasPlayingIsNotAFailureHere() async throws {
    let player = FakePlayer()
    player.play()
    let fixture = try started(lender: RecordingLender(), player: player, features: [PlaybackFailure.self])
    player.send(.failed("bad"))
    await settle()
    XCTAssertTrue(fixture.requests.requests.isEmpty)
  }

  func testASavedPlaceIsJumpedToAsTheVideoLoads() async throws {
    let fixture = try started(place: 300)
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [300])
    XCTAssertEqual(fixture.player.state, .playing)
  }

  func testASavedPlaceReachedAfterTheAppWentAwayStaysPaused() async throws {
    let fixture = try started(place: 300)
    fixture.model.scenePhaseChanged(.background)
    fixture.model.scenePhaseChanged(.active)
    fixture.player.send(.ready)
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [300])
    XCTAssertFalse(fixture.player.wantsToPlay, "the video plays by itself")
  }

  func testAPlaceFromTheScreenWinsOverTheSavedOne() async throws {
    let fixture = try started(options: WatchOptions(startAt: 50), place: 300)
    fixture.player.send(.ready)
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [50])
  }

  func testASavedPlaceUnderAMinuteIsNoPlaceAndOneFromAMinuteOnIsOpened() async throws {
    let brief = try started(place: 59)
    brief.player.send(.ready)
    let longer = try started(place: 61)
    longer.player.send(.ready)
    await settle()
    XCTAssertTrue(brief.player.seekTargets.isEmpty)
    XCTAssertEqual(brief.infoTitles, [])
    XCTAssertEqual(longer.player.seekTargets, [61])
  }

  func testAPlaceFromTheScreenUnderAMinuteStaysExact() async throws {
    let fixture = try started(options: WatchOptions(startAt: 30), place: 59)
    fixture.player.send(.ready)
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [30])
  }

  func testNoPlaceNoJumpAndNoPlayFromStart() async throws {
    let fixture = try started()
    fixture.player.send(.ready)
    await settle()
    XCTAssertTrue(fixture.player.seekTargets.isEmpty)
    XCTAssertEqual(fixture.infoTitles, [])
  }

  func testABroadcastAndABorrowedPlayerAreNeverMoved() async throws {
    let live = try started(.live, place: 300)
    live.player.send(.ready)
    let borrowedPlayer = FakePlayer()
    borrowedPlayer.play()
    let borrowed = try started(place: 300, lender: RecordingLender(), player: borrowedPlayer)
    borrowedPlayer.send(.ready)
    await settle()
    XCTAssertTrue(live.player.seekTargets.isEmpty)
    XCTAssertTrue(borrowed.player.seekTargets.isEmpty)
  }

  func testAPlayerOverAKeptSplitStillResumesAtTheSavedPlace() async throws {
    let fixture = try started(options: WatchOptions(isOverSplit: true), place: 300)
    fixture.player.send(.ready)
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [300])
  }

  private static let resuming: [any PlayerFeature.Type] = [Reconnecting.self, ResumePlace.self]

  func testAPlacePastTheVideosOwnEndStartsOver() async throws {
    let fixture = try started(options: WatchOptions(startAt: 595), features: Self.resuming)
    fixture.player.duration = 590
    fixture.player.send(.ready)
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [595, 0])
    XCTAssertEqual(fixture.player.state, .playing)
  }

  func testAnEndReportedBeforeReadyStartsOverAndALaterOneLeaves() async throws {
    var video = Video.recorded
    video.durationSeconds = nil
    let fixture = try started(video, place: 900, features: Self.resuming)
    fixture.player.pause()
    fixture.player.send(.ended)
    fixture.player.send(.ready)
    await settle()
    XCTAssertEqual(fixture.requests.leaves, 0, "the page closed")
    XCTAssertEqual(fixture.player.seekTargets.prefix(2), [900, 0])
    XCTAssertEqual(fixture.player.state, .playing)

    fixture.player.send(.ended)
    await settle()
    XCTAssertEqual(fixture.requests.leaves, 1)
  }

  func testAnAppThatGoesAwayIsNotStartedByStartingOver() async throws {
    let fixture = try started(place: 900)
    fixture.model.scenePhaseChanged(.background)
    fixture.model.scenePhaseChanged(.active)
    fixture.player.send(.ready)
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [900, 0])
    XCTAssertFalse(fixture.player.wantsToPlay, "the video plays by itself")
  }

  func testACatalogLengthThatIsTooShortKeepsThePlace() async throws {
    var video = Video.recorded
    video.durationSeconds = 100
    let fixture = try started(video, place: 300)
    fixture.player.send(.ready)
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [300])
  }

  func testAVideoLeftBeforeTheJumpRunsIsNotMoved() async throws {
    let fixture = try started(place: 300)
    fixture.model.close()
    await settle()
    XCTAssertTrue(fixture.player.seekTargets.isEmpty)
  }

  func testOnlyTheFirstReadyMovesTheVideo() async throws {
    let fixture = try started(place: 300)
    fixture.player.send(.ready)
    await settle()
    fixture.player.send(.firstFrame)
    fixture.player.send(.ready)
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [300])
  }

  func testPlayFromStartIsOfferedWithAPlaceAndSeeksToTheStart() async throws {
    let fixture = try started(place: 300)
    await fixture.tick()
    XCTAssertEqual(fixture.infoTitles, ["Watch from Start"])
    try trigger(XCTUnwrap(fixture.surface.infoViewActions.first))
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [300, 0])
  }

  func testTheFallbackPlayerStartsAtTheSavedPlaceToo() async throws {
    let fixture = try started(.captioned, place: 200, features: [PlaybackFailure.self, ResumePlace.self])
    fixture.player.send(.failed("bad"))
    await settle()
    let plain = try XCTUnwrap(fixture.made.last)
    XCTAssertEqual(plain.seekTargets, [200])
  }
}

extension PlaybackStartTests {
  func testAJumpThatNeverReportsLeavesPlacesBeingSaved() async throws {
    let player = FakePlayer()
    player.holdsSeeks = true
    let fixture = try started(place: 300, player: player)
    player.position = 320
    await fixture.tick(20)
    XCTAssertEqual(fixture.places.place(for: "recorded"), 320)
    player.releaseHeldSeeks()
  }

  func testAPlayerReplacedDuringTheJumpLeavesPlacesBeingSaved() async throws {
    let player = FakePlayer()
    player.holdsSeeks = true
    let fixture = try started(place: 300, player: player)
    let second = FakePlayer()
    second.duration = 600
    fixture.model.swapPlayer(to: second)
    player.releaseHeldSeeks()
    await settle()
    second.play()
    second.position = 320
    await fixture.tick(20)
    XCTAssertEqual(fixture.places.place(for: "recorded"), 320)
  }
}
