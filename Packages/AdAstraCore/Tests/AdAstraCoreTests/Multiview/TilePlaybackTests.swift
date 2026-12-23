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

  func testTenSecondsWaitingIsADropAndNineAreNot() {
    var tile = playing()
    for _ in 0 ..< 9 { XCTAssertEqual(tile.tick(isWaiting: true), .none) }
    XCTAssertEqual(tile.phase, .playing)
    XCTAssertEqual(tile.tick(isWaiting: true), .attempt(isFirst: true))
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

  func testGivingUpAfterAnHourMeansItCannotPlay() {
    var tile = playing()
    tile.failed(on: live, closedByRedirect: false)
    var last = TileOutcome.none
    for _ in 0 ..< Int(Reconnector.giveUpAfter) { last = tile.tick(isWaiting: true) }
    XCTAssertEqual(last, .cannotPlay)
    XCTAssertEqual(tile.phase, .cannotPlay)
  }

  func testTheCatalogSayingEndedChangesNothingForAPictureThatKeepsPlaying() {
    var tile = playing()
    XCTAssertEqual(tile.catalogEnded(isStopped: false), .none)
    XCTAssertEqual(tile.phase, .playing)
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
}
