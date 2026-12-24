import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class FakePlayerTests: XCTestCase {
  func testLiveVideoMovesItsSeekableWindowWhilePlaying() throws {
    let player = FakePlayer()
    try player.load(XCTUnwrap(URL(string: "https://example.com/a.m3u8")), isLive: true)
    player.seekableRange = 0 ... 100
    player.waitsToMinimizeStalling = false
    player.start(at: 100, hostTime: 5)
    player.advance(by: 10)
    XCTAssertEqual(player.position, 110)
    XCTAssertEqual(player.seekableRange, 10 ... 110)
    XCTAssertEqual(player.startedAt?.hostTime, 5)
  }

  func testPausedPlayerDoesNotMove() {
    let player = FakePlayer()
    player.advance(by: 10)
    XCTAssertEqual(player.position, 0)
  }

  func testDateSeeksLandWhereTheOriginPlacesThem() async {
    let player = FakePlayer()
    let origin = Date(timeIntervalSince1970: 1000)
    player.dateOrigin = origin
    player.seekLandsOff = 3
    let reached = await player.seek(to: origin.addingTimeInterval(50))
    XCTAssertTrue(reached)
    XCTAssertEqual(player.position, 53)
    XCTAssertEqual(player.currentDate, origin.addingTimeInterval(53))
  }

  func testEndsAtItsDurationAndTellsEveryListener() async {
    let player = FakePlayer()
    player.duration = 10
    let first = player.events()
    let second = player.events()
    player.play()
    player.advance(by: 12)
    var iterators = (first.makeAsyncIterator(), second.makeAsyncIterator())
    let one = await iterators.0.next()
    let two = await iterators.1.next()
    XCTAssertEqual(one, .ended)
    XCTAssertEqual(two, .ended)
    XCTAssertEqual(player.position, 10)
  }

  func testFailureAndCloseReachTheStream() async {
    let player = FakePlayer()
    let stream = player.events()
    player.fail("boom")
    player.close()
    var seen: [PlaybackEvent] = []
    for await event in stream { seen.append(event) }
    XCTAssertEqual(seen, [.failed("boom")])
    XCTAssertTrue(player.isClosed)
  }

  func testEveryStartIsListedWithWhetherWaitingWasOnAtThatMoment() {
    let player = FakePlayer()
    player.waitsToMinimizeStalling = false
    player.start(at: 1, hostTime: 5)
    player.waitsToMinimizeStalling = true
    player.start(at: 2, hostTime: 6)
    XCTAssertEqual(player.starts, [
      FakePlayer.Start(seconds: 1, hostTime: 5, waited: false), FakePlayer.Start(seconds: 2, hostTime: 6, waited: true),
    ])
    XCTAssertEqual(player.startedAt?.seconds, 2)
    XCTAssertEqual(player.startedAt?.hostTime, 6)
  }

  func testAStartWhileWaitingIsOnIsListedButDoesNothing() {
    let player = FakePlayer()
    player.waitsToMinimizeStalling = true
    player.start(at: 10, hostTime: 5)
    XCTAssertEqual(player.starts.count, 1)
    XCTAssertEqual(player.position, 0)
    XCTAssertFalse(player.wantsToPlay)
    XCTAssertEqual(player.state, .paused)
  }

  func testAPrerollCanFailAFewTimesAndThenWork() async {
    let player = FakePlayer()
    player.prerollFailures = 2
    let results = await [player.preroll(), player.preroll(), player.preroll()]
    XCTAssertEqual(results, [false, false, true])
    player.prerollSucceeds = false
    let always = await player.preroll()
    XCTAssertFalse(always)
  }

  func testAPrerollThatHangsReturnsOnlyWhenItsTaskIsCancelled() async {
    let player = FakePlayer()
    player.prerollHangs = true
    var returned = false
    let hung = Task {
      let result = await player.preroll()
      returned = true
      return result
    }
    await settle()
    XCTAssertFalse(returned)
    hung.cancel()
    let result = await hung.value
    XCTAssertFalse(result)
    XCTAssertTrue(returned)
  }

  func testASeekCanFailAFewTimesWithoutMovingAndThenWork() async {
    let player = FakePlayer()
    player.seekFailures = 1
    let first = await player.seek(to: 5, tolerance: 0)
    XCTAssertFalse(first)
    XCTAssertEqual(player.position, 0)
    let second = await player.seek(to: 5, tolerance: 0)
    XCTAssertTrue(second)
    XCTAssertEqual(player.position, 5)
  }
}
