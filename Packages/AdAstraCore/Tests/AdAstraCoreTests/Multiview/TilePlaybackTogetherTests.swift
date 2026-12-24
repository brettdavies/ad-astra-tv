@testable import AdAstraCore
import XCTest

final class TilePlaybackTogetherTests: XCTestCase {
  private let recording = MultiviewFixture.video("r", minutesAgo: 600, live: false)

  private func playing() -> TilePlayback {
    var tile = TilePlayback(isLive: false)
    tile.started()
    return tile
  }

  func testAHeldTileNeverCountsItsWaiting() {
    var tile = playing()
    for _ in 0 ..< 30 { XCTAssertEqual(tile.tick(isWaiting: true, holds: true), .none) }
    XCTAssertEqual(tile.phase, .playing)
    for _ in 0 ..< 9 { XCTAssertEqual(tile.tick(isWaiting: true), .none) }
    XCTAssertEqual(tile.tick(isWaiting: true), .attempt(isFirst: true))
  }

  func testAHoldAlsoCoversTheWatchAfterAReturn() {
    var tile = playing()
    tile.failed(on: recording, closedByRedirect: false)
    tile.started()
    for _ in 0 ..< 30 { XCTAssertEqual(tile.tick(isWaiting: true, holds: true), .none) }
    XCTAssertEqual(tile.phase, .playing)
  }

  func testAHoldThatIsNotSetChangesNothing() {
    var plain = playing()
    var held = playing()
    for _ in 0 ..< 10 {
      XCTAssertEqual(plain.tick(isWaiting: true), held.tick(isWaiting: true, holds: false))
    }
    XCTAssertEqual(plain, held)
  }

  func testHandingOverStartsTheReconnectingWithoutMarkingAnAddressAsFailed() {
    var tile = playing()
    let before = tile.address
    XCTAssertEqual(tile.handedOver(), .attempt(isFirst: true))
    XCTAssertEqual(tile.phase, .reconnecting)
    XCTAssertEqual(tile.address, before)
    XCTAssertEqual(tile.handedOver(), .none)
  }

  func testHandingOverSoonAfterARecoveryGoesBackToReconnectingAsTheSameOutage() {
    var tile = playing()
    tile.failed(on: recording, closedByRedirect: false)
    tile.started()
    XCTAssertEqual(tile.handedOver(), .none)
    XCTAssertEqual(tile.phase, .reconnecting)
    XCTAssertTrue(tile.isRelapsing)
  }

  func testHandingOverAnEndedTileDoesNothing() {
    var tile = playing()
    tile.ended()
    XCTAssertEqual(tile.handedOver(), .none)
    XCTAssertEqual(tile.phase, .ended)
  }

  func testAnEndedTileCanComeBackAndPlayAgain() {
    var tile = playing()
    tile.ended()
    XCTAssertTrue(tile.isOver)
    tile.revive()
    XCTAssertFalse(tile.isOver)
    XCTAssertEqual(tile.phase, .opening)
    XCTAssertEqual(tile.started(), .none)
    XCTAssertEqual(tile.phase, .playing)
    XCTAssertEqual(tile.failed(on: recording, closedByRedirect: false), .attempt(isFirst: true))
  }

  func testAStartFromThePlayerThatWasHandedOverDoesNotEndTheTryThatReplacesIt() {
    var tile = playing()
    XCTAssertEqual(tile.handedOver(), .attempt(isFirst: true))
    XCTAssertEqual(tile.started(), .none)
    XCTAssertEqual(tile.phase, .reconnecting)
    tile.replaced()
    XCTAssertEqual(tile.started(), .recovered)
    XCTAssertEqual(tile.phase, .playing)
  }

  func testAStartFromThePlayerThatWasHandedOverInARelapseWaitsForTheNextTry() {
    var tile = playing()
    tile.failed(on: recording, closedByRedirect: false)
    XCTAssertEqual(tile.started(), .recovered)
    XCTAssertEqual(tile.handedOver(), .none)
    XCTAssertTrue(tile.isRelapsing)
    XCTAssertEqual(tile.started(), .none)
    XCTAssertEqual(tile.phase, .reconnecting)
    var attempts: [Int] = []
    for second in 1 ... 6 where tile.tick(isWaiting: false) == .attempt(isFirst: false) { attempts.append(second) }
    XCTAssertEqual(attempts, [5], "nothing started the next try")
    tile.replaced()
    XCTAssertEqual(tile.started(), .recovered)
    XCTAssertTrue(tile.isRelapsing)
  }

  func testAHandOverWithNoNewPlayerGivesUpAfterAnHourLikeAnyOtherDrop() {
    var tile = playing()
    tile.handedOver()
    tile.started()
    var outcomes: [TileOutcome] = []
    for _ in 0 ..< 3600 { outcomes.append(tile.tick(isWaiting: false)) }
    XCTAssertEqual(outcomes.last, .cannotPlay)
    XCTAssertEqual(tile.phase, .cannotPlay)
  }

  func testARecordingHandedOverBeforeItOpenedStillOwnsItsFailuresAfterALateStart() {
    var tile = TilePlayback(isLive: false)
    XCTAssertEqual(tile.handedOver(), .attempt(isFirst: true))
    XCTAssertEqual(tile.started(), .none)
    XCTAssertEqual(tile.attemptFailed(on: recording, closedByRedirect: false), .none)
    XCTAssertEqual(tile.phase, .reconnecting)
  }

  func testAnEndedTileThatWasHandedOverTakesItsStartAfterComingBack() {
    var tile = playing()
    tile.handedOver()
    tile.ended()
    tile.revive()
    XCTAssertEqual(tile.started(), .none)
    XCTAssertEqual(tile.phase, .playing)
  }

  func testAHandedOverTileThatGaveUpAndIsRetriedIsStartedByItsNewPlayer() {
    var tile = playing()
    tile.handedOver()
    XCTAssertEqual(tile.addressClosed(), .cannotPlay)
    XCTAssertEqual(tile.retry(), .attempt(isFirst: false))
    XCTAssertEqual(tile.started(), .none)
    XCTAssertEqual(tile.phase, .reconnecting)
    tile.replaced()
    XCTAssertEqual(tile.started(), .recovered)
  }

  func testALentTileHandedOverComesBackPlayingWhenTheViewerLeavesFullScreen() {
    var tile = playing()
    tile.lend()
    XCTAssertEqual(tile.handedOver(), .attempt(isFirst: true))
    XCTAssertEqual(tile.takeBack(isPlaying: true), .recovered)
    XCTAssertEqual(tile.phase, .playing)
  }

  func testOnlyAnEndedTileComesBack() {
    var tile = playing()
    tile.revive()
    XCTAssertEqual(tile.phase, .playing)
    var stuck = TilePlayback(isLive: false)
    stuck.addressClosed()
    stuck.revive()
    XCTAssertEqual(stuck.phase, .cannotPlay)
  }
}
