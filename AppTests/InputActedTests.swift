import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import UIKit
import XCTest

@MainActor
final class InputActedTests: XCTestCase {
  typealias Feed = ManifestFeed

  private func hangingAtFiveSeconds() async throws -> AppFixture {
    let fixture = try AppFixture(saved: Feed.data([Feed.video("old")], generatedAt: "2026-12-23T19:59:00Z"), test: self)
    try await fixture.startHanging(sleepers: 3)
    await fixture.advance(by: 3)
    let ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok, "the saved copy was not used at 3 seconds")
    await fixture.advance(by: 2)
    return fixture
  }

  private func moveFocus(_ heading: UIFocusHeading, in fixture: AppFixture) {
    if PressObserver.countsAsActing(heading) { fixture.model.pressed() }
  }

  func testAFocusMoveWithAHeadingAtFiveSecondsLeavesTheListAlone() async throws {
    let fixture = try await hangingAtFiveSeconds()
    moveFocus(.right, in: fixture)
    fixture.answer(Feed.data([Feed.live("now")]))
    let ok = await waitUntil { fixture.catalogIsFresh }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(fixture.model.history, ["opening", "gallery"])
  }

  func testAFocusMoveWithoutAHeadingAtFiveSecondsStillOpensTheLiveVideo() async throws {
    let fixture = try await hangingAtFiveSeconds()
    moveFocus([], in: fixture)
    fixture.answer(Feed.data([Feed.live("now")]))
    let ok = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(ok)
  }

  func testAPressWhileTheReturnWaitsKeepsTheListWhenTheAnswerBringsSomethingLive() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.scenePhaseChanged(.background)
    fixture.fetcher.reply(.hang)
    fixture.model.scenePhaseChanged(.active)
    let waiting = await waitUntil { fixture.fetcher.pendingRequests == 1 }
    XCTAssertTrue(waiting)

    fixture.model.pressed()
    fixture.answer(Feed.data([Feed.live("now"), Feed.video("old")]))
    let returned = await waitUntil { !fixture.model.isReturning }
    XCTAssertTrue(returned)
    await settle()

    XCTAssertEqual(fixture.model.screen.name, "gallery", "the return rules replaced the list")
    XCTAssertEqual(fixture.bin.players.count, 0)
  }

  func testAPressWhileTheReturnWaitsStillPlaysALiveVideoOnScreenAtTheLiveEdge() async throws {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data([Feed.live("now")]))
    fixture.model.start()
    var ok = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(ok)
    let player = fixture.bin.players[0]
    player.seekableRange = 100 ... 300
    player.state = .playing
    fixture.model.scenePhaseChanged(.background)
    XCTAssertEqual(player.state, .paused, "the video kept playing in the background")
    fixture.fetcher.reply(.hang)
    fixture.model.scenePhaseChanged(.active)
    ok = await waitUntil { fixture.fetcher.pendingRequests == 1 }
    XCTAssertTrue(ok)

    fixture.model.pressed()
    fixture.answer(Feed.data([Feed.live("now")]))

    ok = await waitUntil { player.seekTargets.last == 300 && player.state == .playing }
    XCTAssertTrue(ok, "the live video stayed paused")
    XCTAssertEqual(fixture.bin.players.count, 1)
    XCTAssertEqual(fixture.model.screen.name, "player")
  }

  func testOnlyAFocusMoveWithAHeadingCountsAsActing() {
    for heading: UIFocusHeading in [.up, .down, .left, .right, .next, .previous] {
      XCTAssertTrue(PressObserver.countsAsActing(heading), "\(heading)")
    }
    XCTAssertFalse(PressObserver.countsAsActing([]))
  }
}
