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
