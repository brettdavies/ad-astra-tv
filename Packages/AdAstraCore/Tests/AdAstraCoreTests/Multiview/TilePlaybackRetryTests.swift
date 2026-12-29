@testable import AdAstraCore
import XCTest

final class TilePlaybackRetryTests: XCTestCase {
  private let live = MultiviewFixture.video("a")
  private let recording = MultiviewFixture.video("r", minutesAgo: 600, live: false)

  private func cannotPlay(live isLive: Bool = true) -> TilePlayback {
    var tile = TilePlayback(isLive: isLive)
    tile.addressClosed()
    return tile
  }

  func testALivestreamIsStoppedAfterThreeSecondsOfWaitingAndUntilItPlaysAgain() {
    var tile = TilePlayback(isLive: true)
    tile.started()
    for _ in 0 ..< 2 { tile.tick(isWaiting: true) }
    XCTAssertFalse(tile.isStopped, "an ordinary short buffer counted as a stop")
    tile.tick(isWaiting: true)
    XCTAssertTrue(tile.isStopped)
    tile.started()
    XCTAssertFalse(tile.isStopped)
  }

  func testATileThatCannotPlayTriesAgainAsAQuietReconnect() {
    var tile = cannotPlay()
    XCTAssertTrue(tile.isOver)
    XCTAssertEqual(tile.retry(), .attempt(isFirst: false))
    XCTAssertEqual(tile.phase, .reconnecting)
    XCTAssertFalse(tile.isOver)
  }

  func testRetryingDoesNothingToATileThatIsNotStuck() {
    var playing = TilePlayback(isLive: true)
    playing.started()
    XCTAssertEqual(playing.retry(), .none)
    XCTAssertEqual(playing.phase, .playing)
    var ended = TilePlayback(isLive: false)
    ended.ended()
    XCTAssertEqual(ended.retry(), .none)
    XCTAssertEqual(ended.phase, .ended)
  }

  func testAnAddressTheRedirectCheckClosedStaysClosed() {
    var tile = TilePlayback(isLive: true)
    tile.failed(on: live, closedByRedirect: true)
    tile.addressClosed()
    XCTAssertTrue(tile.address.isClosed(for: live))
    tile.retry()
    XCTAssertTrue(tile.address.isClosed(for: live))
    XCTAssertNil(tile.address.url(for: live))
  }

  func testALiveTileThatKeepsFailingKeepsTryingEveryFiveSecondsInsteadOfWaitingForever() {
    var tile = cannotPlay()
    tile.retry()
    for _ in 0 ..< 4 { XCTAssertEqual(tile.tick(isWaiting: false), .none) }
    XCTAssertEqual(tile.tick(isWaiting: false), .attempt(isFirst: false))
    XCTAssertEqual(tile.phase, .reconnecting)
  }

  func testARecordingThatNeverStartedCannotPlayAgainWhenTheNewAttemptFails() {
    var tile = cannotPlay(live: false)
    tile.retry()
    XCTAssertEqual(tile.attemptFailed(on: recording, closedByRedirect: false), .cannotPlay)
    XCTAssertEqual(tile.phase, .cannotPlay)
  }

  func testARetriedTilePlaysWhenItsPictureComes() {
    var tile = cannotPlay()
    tile.retry()
    XCTAssertEqual(tile.started(), .recovered)
    XCTAssertEqual(tile.phase, .playing)
  }

  func testATileThatGaveUpAfterAnHourTriesAgainFromTheStart() {
    var tile = TilePlayback(isLive: true)
    tile.started()
    tile.failed(on: live, closedByRedirect: false)
    var outcome = TileOutcome.none
    for _ in 0 ..< 3600 where outcome != .cannotPlay { outcome = tile.tick(isWaiting: false) }
    XCTAssertEqual(tile.phase, .cannotPlay)
    XCTAssertEqual(tile.retry(), .attempt(isFirst: false))
    XCTAssertEqual(tile.secondsDown, 0)
  }

  func testAPictureLentAfterADropGoesOnCountingTheSecondsItHolds() {
    var tile = TilePlayback(isLive: true)
    tile.started()
    tile.failed(on: live, closedByRedirect: false)
    tile.started()
    tile.lend()
    for _ in 0 ..< 30 { tile.tick(isWaiting: false) }
    XCTAssertTrue(tile.isSteady)
  }
}
