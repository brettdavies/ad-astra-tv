@testable import AdAstraCore
import XCTest

final class ReconnectorTests: XCTestCase {
  private func waitOut(_ reconnector: inout Reconnector, seconds: Int) -> Reconnector.Step {
    var last = Reconnector.Step.none
    for _ in 0 ..< seconds { last = reconnector.tick(isWaiting: true) }
    return last
  }

  private func dropped() -> Reconnector {
    var reconnector = Reconnector()
    _ = reconnector.itemFailed()
    return reconnector
  }

  func testWaitingForTenSecondsIsADropAndTheFirstTryIsAtOnce() {
    var reconnector = Reconnector()
    XCTAssertEqual(waitOut(&reconnector, seconds: 9), .none)
    XCTAssertEqual(reconnector.phase, .watching)
    XCTAssertEqual(reconnector.tick(isWaiting: true), .attempt)
    XCTAssertEqual(reconnector.phase, .trying)
    XCTAssertEqual(reconnector.secondsDown, 0)
  }

  func testSixtySecondsOfPausingNeverReconnects() {
    var reconnector = Reconnector()
    for _ in 0 ..< 60 { XCTAssertEqual(reconnector.tick(isWaiting: false), .none) }
    XCTAssertEqual(reconnector.phase, .watching)
  }

  func testAPlayingSecondRestartsTheWaitingCount() {
    var reconnector = Reconnector()
    _ = waitOut(&reconnector, seconds: 9)
    XCTAssertEqual(reconnector.tick(isWaiting: false), .none)
    XCTAssertEqual(waitOut(&reconnector, seconds: 9), .none)
    XCTAssertEqual(reconnector.tick(isWaiting: true), .attempt)
  }

  func testAUserMoveRestartsTheWaitingCount() {
    var reconnector = Reconnector()
    _ = waitOut(&reconnector, seconds: 9)
    reconnector.userMoved()
    XCTAssertEqual(waitOut(&reconnector, seconds: 9), .none)
    XCTAssertEqual(reconnector.tick(isWaiting: true), .attempt)
  }

  func testAFailedItemIsADropAtOnceAndASecondFailureChangesNothing() {
    var reconnector = Reconnector()
    XCTAssertEqual(reconnector.itemFailed(), .attempt)
    XCTAssertEqual(reconnector.tick(isWaiting: false), .none)
    XCTAssertEqual(reconnector.itemFailed(), .none)
    XCTAssertEqual(reconnector.secondsDown, 1)
  }

  func testTriesComeEveryFiveSecondsForAMinuteThenEveryFifteen() {
    var reconnector = dropped()
    var tries: [Double] = []
    for _ in 0 ..< 130 where reconnector.tick(isWaiting: true) == .attempt {
      tries.append(reconnector.secondsDown)
    }
    XCTAssertEqual(tries, [5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60, 75, 90, 105, 120])
  }

  func testTheLongStateStartsAtSixtySeconds() {
    var reconnector = dropped()
    _ = waitOut(&reconnector, seconds: 59)
    XCTAssertEqual(reconnector.phase, .trying)
    _ = reconnector.tick(isWaiting: true)
    XCTAssertEqual(reconnector.phase, .longTrying)
  }

  func testItGivesUpAtThreeThousandSixHundredSecondsAndThenStaysQuiet() {
    var reconnector = dropped()
    XCTAssertNotEqual(waitOut(&reconnector, seconds: 3599), .giveUp)
    XCTAssertEqual(reconnector.phase, .longTrying)
    XCTAssertEqual(reconnector.tick(isWaiting: true), .giveUp)
    XCTAssertEqual(reconnector.phase, .gaveUp)
    XCTAssertEqual(reconnector.tick(isWaiting: true), .none)
    XCTAssertEqual(reconnector.itemFailed(), .none)
  }

  func testAHeldSecondCountsForNothing() {
    var reconnector = dropped()
    for _ in 0 ..< 30 { XCTAssertEqual(reconnector.tick(isWaiting: true, isHeld: true), .none) }
    XCTAssertEqual(reconnector.secondsDown, 0)
    XCTAssertEqual(waitOut(&reconnector, seconds: 5), .attempt)
  }

  func testRecoveringStartsAFreshCountForTheNextDrop() {
    var reconnector = dropped()
    _ = waitOut(&reconnector, seconds: 70)
    reconnector.recovered()
    XCTAssertEqual(reconnector.phase, .watching)
    XCTAssertEqual(reconnector.secondsDown, 0)
    XCTAssertEqual(reconnector.itemFailed(), .attempt)
    XCTAssertEqual(reconnector.phase, .trying)
    XCTAssertEqual(waitOut(&reconnector, seconds: 4), .none)
    XCTAssertEqual(reconnector.tick(isWaiting: true), .attempt)
  }

  func testAWaitingDropDoesNotCountSecondsBeforeTheTenth() {
    var reconnector = Reconnector()
    _ = waitOut(&reconnector, seconds: 10)
    XCTAssertEqual(reconnector.secondsDown, 0)
  }
}
