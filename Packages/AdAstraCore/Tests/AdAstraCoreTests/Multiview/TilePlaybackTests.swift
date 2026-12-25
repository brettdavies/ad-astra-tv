@testable import AdAstraCore
import XCTest

final class TilePlaybackTests: XCTestCase {
  private let live = MultiviewFixture.video("a")
  private let recording = MultiviewFixture.video("r", minutesAgo: 600, live: false)

  private func playing(live isLive: Bool = true) -> TilePlayback {
    var tile = TilePlayback(isLive: isLive)
    tile.started()
    return tile
  }

  func testATileStartsOpeningAndPlaysOnItsFirstFrame() {
    var tile = TilePlayback(isLive: true)
    XCTAssertEqual(tile.phase, .opening)
    XCTAssertEqual(tile.started(), .none)
    XCTAssertEqual(tile.phase, .playing)
  }

  func testALiveItemThatFailsTriesAgainAndTheSecondDropIsNotTheFirst() {
    var tile = playing()
    XCTAssertEqual(tile.failed(on: live, closedByRedirect: false), .attempt(isFirst: true))
    XCTAssertEqual(tile.phase, .reconnecting)
    XCTAssertEqual(tile.failed(on: live, closedByRedirect: false), .none)
    for _ in 0 ..< 4 { XCTAssertEqual(tile.tick(isWaiting: true), .none) }
    XCTAssertEqual(tile.tick(isWaiting: true), .attempt(isFirst: false))
  }

  func testAReturnedPictureEndsTheDropOnce() {
    var tile = playing()
    tile.failed(on: live, closedByRedirect: false)
    XCTAssertEqual(tile.started(), .recovered)
    XCTAssertEqual(tile.phase, .playing)
    XCTAssertEqual(tile.started(), .none)
  }

  func testAWaitThatEndsBeforeTenSecondsStartsOver() {
    var tile = playing()
    for _ in 0 ..< 9 { tile.tick(isWaiting: true) }
    tile.tick(isWaiting: false)
    for _ in 0 ..< 9 { XCTAssertEqual(tile.tick(isWaiting: true), .none) }
  }

  func testARecordingThatFailsBeforeItStartsCannotPlay() {
    var tile = TilePlayback(isLive: false)
    XCTAssertEqual(tile.failed(on: recording, closedByRedirect: false), .cannotPlay)
    XCTAssertEqual(tile.phase, .cannotPlay)
    XCTAssertTrue(tile.isOver)
  }

  func testARecordingThatFailsAfterItStartedReconnects() {
    var tile = playing(live: false)
    XCTAssertEqual(tile.failed(on: recording, closedByRedirect: false), .attempt(isFirst: true))
  }

  func testALiveTileThatNeverStartedStillReconnects() {
    var tile = TilePlayback(isLive: true)
    XCTAssertEqual(tile.failed(on: live, closedByRedirect: false), .attempt(isFirst: true))
  }

  func testAnEndedPictureStaysEndedAndIgnoresLaterEvents() {
    var tile = playing()
    XCTAssertEqual(tile.ended(), .ended)
    XCTAssertEqual(tile.phase, .ended)
    XCTAssertEqual(tile.failed(on: live, closedByRedirect: false), .none)
    XCTAssertEqual(tile.started(), .none)
    XCTAssertEqual(tile.phase, .ended)
  }

  func testTheCatalogSayingEndedWhileDroppedEndsTheTile() {
    var tile = playing()
    tile.failed(on: live, closedByRedirect: false)
    XCTAssertEqual(tile.catalogEnded(isStopped: true), .ended)
    XCTAssertEqual(tile.phase, .ended)
  }

  func testAnEndedBroadcastThatDropsLaterEndsInsteadOfReconnecting() {
    var tile = playing()
    tile.catalogEnded(isStopped: false)
    XCTAssertEqual(tile.failed(on: live, closedByRedirect: false), .ended)
  }

  func testTheCatalogEndingARecordingChangesNothing() {
    var tile = playing(live: false)
    XCTAssertEqual(tile.catalogEnded(isStopped: true), .none)
  }

  func testARedirectThatClosedTheAddressIsRemembered() {
    var tile = playing()
    tile.failed(on: live, closedByRedirect: true)
    XCTAssertTrue(tile.address.isClosed(for: live))
    XCTAssertEqual(tile.addressClosed(), .cannotPlay)
  }

  func testAHiddenSecondPlayerThatTheRedirectCheckClosedIsNeverOpenedAgain() {
    var tile = playing()
    tile.failed(on: live, closedByRedirect: false)
    tile.attemptFailed(on: live, closedByRedirect: true)
    XCTAssertTrue(tile.address.isClosed(for: live))
    XCTAssertNil(tile.address.url(for: live))
  }

  func testWhileLentFailuresAreHeldAndTheCountDoesNotMove() {
    var tile = playing()
    tile.lend()
    XCTAssertEqual(tile.failed(on: live, closedByRedirect: false), .none)
    for _ in 0 ..< 30 { XCTAssertEqual(tile.tick(isWaiting: true), .none) }
    XCTAssertEqual(tile.phase, .playing)
    XCTAssertEqual(tile.secondsDown, 0)
  }

  func testAFailureHeldWhileLentReconnectsOnReturn() {
    var tile = playing()
    tile.lend()
    tile.failed(on: live, closedByRedirect: false)
    XCTAssertEqual(tile.takeBack(isPlaying: false), .attempt(isFirst: true))
    XCTAssertFalse(tile.isLent)
  }

  func testAnEndHeldWhileLentEndsTheTileOnReturn() {
    var tile = playing()
    tile.lend()
    tile.ended()
    XCTAssertEqual(tile.takeBack(isPlaying: false), .ended)
    XCTAssertEqual(tile.phase, .ended)
  }

  func testAQuietLentTileComesBackPlayingWithNothingToDo() {
    var tile = playing()
    tile.lend()
    XCTAssertEqual(tile.takeBack(isPlaying: true), .none)
    XCTAssertEqual(tile.phase, .playing)
  }

  func testATileThatBeganReconnectingBeforeBeingLentKeepsCountingFromWhereItWasOnReturn() {
    var tile = playing()
    tile.failed(on: live, closedByRedirect: false)
    tile.tick(isWaiting: true)
    tile.lend()
    for _ in 0 ..< 20 { tile.tick(isWaiting: true) }
    XCTAssertEqual(tile.secondsDown, 1)
    XCTAssertEqual(tile.takeBack(isPlaying: true), .recovered)
  }

  func testAStreamThatReturnsAndFailsAgainWithinThirtySecondsStaysOneOutageWithTheSameGaps() {
    var tile = playing()
    XCTAssertEqual(tile.failed(on: live, closedByRedirect: false), .attempt(isFirst: true))
    XCTAssertEqual(tile.started(), .recovered)
    XCTAssertFalse(tile.isRelapsing)
    for _ in 0 ..< 5 { tile.tick(isWaiting: false) }
    XCTAssertEqual(tile.failed(on: live, closedByRedirect: false), .none, "it tried again at once")
    XCTAssertEqual(tile.phase, .reconnecting)
    XCTAssertTrue(tile.isRelapsing)
    var attempts: [Int] = []
    for second in 1 ... 6 where tile.tick(isWaiting: true) == .attempt(isFirst: false) { attempts.append(second) }
    XCTAssertEqual(attempts, [5])
    XCTAssertEqual(tile.started(), .recovered)
    XCTAssertTrue(tile.isRelapsing)
  }

  func testThirtySecondsOfPlayAfterARecoveryMakeTheNextDropANewOutage() {
    var tile = playing()
    tile.failed(on: live, closedByRedirect: false)
    tile.started()
    for _ in 0 ..< 30 { tile.tick(isWaiting: false) }
    XCTAssertEqual(tile.failed(on: live, closedByRedirect: false), .attempt(isFirst: true))
    XCTAssertFalse(tile.isRelapsing)
  }

  func testTwentyNineSecondsOfPlayAfterARecoveryAreNotEnough() {
    var tile = playing()
    tile.failed(on: live, closedByRedirect: false)
    tile.started()
    for _ in 0 ..< 29 { tile.tick(isWaiting: false) }
    XCTAssertEqual(tile.failed(on: live, closedByRedirect: false), .none)
    XCTAssertTrue(tile.isRelapsing)
  }

  func testAStreamThatKeepsFailingAfterEachRecoveryStillGivesUpAfterAnHourDown() {
    var tile = playing()
    tile.failed(on: live, closedByRedirect: false)
    var secondsDown = 0
    while tile.phase != .cannotPlay, secondsDown < 20000 {
      secondsDown += 1
      if case .attempt = tile.tick(isWaiting: true) {
        tile.started()
        tile.tick(isWaiting: false)
        tile.failed(on: live, closedByRedirect: false)
      }
    }
    XCTAssertEqual(tile.phase, .cannotPlay)
    XCTAssertEqual(secondsDown, Int(Reconnector.giveUpAfter))
  }

  func testAStallRightAfterARecoveryIsADropAfterTenSecondsOfWaiting() {
    var tile = playing()
    tile.failed(on: live, closedByRedirect: false)
    tile.started()
    for _ in 0 ..< 9 {
      XCTAssertEqual(tile.tick(isWaiting: true), .none)
      XCTAssertEqual(tile.phase, .playing)
    }
    XCTAssertEqual(tile.tick(isWaiting: true), .none)
    XCTAssertEqual(tile.phase, .reconnecting)
  }

  func testAFailureHeldWhileLentIsDroppedWhenThePictureStartsAgain() {
    var tile = playing()
    tile.lend()
    XCTAssertEqual(tile.failed(on: live, closedByRedirect: false), .none)
    tile.started()
    XCTAssertEqual(tile.takeBack(isPlaying: true), .none)
    XCTAssertEqual(tile.phase, .playing)
  }

  func testAFailureHeldWhileLentIsDroppedWhenAnotherPlayerTakesItsPlaceButAnEndIsKept() {
    var failed = playing()
    failed.lend()
    failed.failed(on: live, closedByRedirect: false)
    failed.replaced()
    XCTAssertEqual(failed.takeBack(isPlaying: true), .none)
    XCTAssertEqual(failed.phase, .playing)
    var ended = playing()
    ended.lend()
    ended.ended()
    ended.replaced()
    XCTAssertEqual(ended.takeBack(isPlaying: true), .ended)
  }

  func testACaptionedRecordingThatFailsBeforeItStartsTriesItsPlainAddressThenCannotPlay() {
    var captioned = recording
    captioned.captionedStreamURL = URL(string: "https://example.com/r-captioned.m3u8")
    var tile = TilePlayback(isLive: false)
    XCTAssertEqual(tile.address.url(for: captioned), captioned.captionedStreamURL)
    XCTAssertEqual(tile.failed(on: captioned, closedByRedirect: false), .attempt(isFirst: true))
    XCTAssertEqual(tile.address.url(for: captioned), captioned.streamURL)
    XCTAssertEqual(tile.attemptFailed(on: captioned, closedByRedirect: false), .cannotPlay)
    XCTAssertEqual(tile.phase, .cannotPlay)
  }

  func testACaptionedRecordingWhosePlainAddressFailsAtOnceCannotPlay() {
    var captioned = recording
    captioned.captionedStreamURL = URL(string: "https://example.com/r-captioned.m3u8")
    var tile = TilePlayback(isLive: false)
    tile.failed(on: captioned, closedByRedirect: false)
    XCTAssertEqual(tile.failed(on: captioned, closedByRedirect: false), .cannotPlay)
  }

  func testACatalogEndIsHeldWhileLentAndAppliesToAReconnectingTileEvenIfNotStopped() {
    var lent = playing()
    lent.lend()
    XCTAssertEqual(lent.catalogEnded(isStopped: true), .none)
    XCTAssertEqual(lent.phase, .playing)
    var down = playing()
    down.failed(on: live, closedByRedirect: false)
    XCTAssertEqual(down.catalogEnded(isStopped: false), .ended)
  }

  func testARemovedPictureGoesOnPlayingAndItsNextFailureCannotPlayUntilTryAgain() {
    var tile = playing()
    XCTAssertEqual(tile.removed(), .none)
    XCTAssertEqual(tile.phase, .playing)
    XCTAssertEqual(tile.failed(on: live, closedByRedirect: false), .cannotPlay)
    XCTAssertEqual(tile.retry(), .attempt(isFirst: false))
  }

  func testARemovalAndAFailureWhileLentCannotPlayWhenTheTileIsTakenBack() {
    var tile = playing()
    tile.lend()
    XCTAssertEqual(tile.removed(), .none)
    XCTAssertEqual(tile.failed(on: live, closedByRedirect: false), .none)
    XCTAssertEqual(tile.takeBack(isPlaying: false), .cannotPlay)
  }

  func testAnAddressTheRedirectCheckClosedWhileLentStaysClosedWhenThePlayerIsReplaced() {
    var captioned = recording
    captioned.captionedStreamURL = URL(string: "https://example.com/r-captioned.m3u8")
    var tile = playing(live: false)
    tile.lend()
    tile.failed(on: captioned, closedByRedirect: true)
    tile.replaced()
    tile.takeBack(isPlaying: false)
    XCTAssertEqual(tile.address.url(for: captioned), captioned.streamURL)
  }
}
