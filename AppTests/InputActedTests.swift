import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import UIKit
import XCTest

@MainActor
final class InputActedTests: XCTestCase {
  typealias Feed = ManifestFeed

  private func observer(
    countsFocusMoves: Bool, heading: UIFocusHeading, presses: @escaping @MainActor () -> Void
  ) throws -> UIWindow {
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.addSubview(
      PressObserver.ObserverView(onPress: presses, countsFocusMoves: countsFocusMoves, headingOf: { _ in heading })
    )
    return window
  }

  private func postAFocusUpdate() {
    NotificationCenter.default.post(name: UIFocusSystem.didUpdateNotification, object: nil)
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

  func testAFocusMoveWithAHeadingReachesAnObserverThatWatchesAndNotOneThatDoesNot() async throws {
    var watched = 0
    var ignored = 0
    let window = try observer(countsFocusMoves: true, heading: .right) { watched += 1 }
    let otherWindow = try observer(countsFocusMoves: false, heading: .right) { ignored += 1 }

    postAFocusUpdate()

    let ok = await waitUntil { watched == 1 }
    XCTAssertTrue(ok, "a focus move with a heading did not count")
    await settle()
    XCTAssertEqual(ignored, 0, "an observer that was not asked to watch counted")
    withExtendedLifetime((window, otherWindow)) {}
  }

  func testAFocusChangeWithoutAHeadingIsNotCountedByAnObserverThatWatches() async throws {
    var watched = 0
    let window = try observer(countsFocusMoves: true, heading: []) { watched += 1 }

    postAFocusUpdate()
    await settle()

    XCTAssertEqual(watched, 0, "a focus change with no heading counted")
    withExtendedLifetime(window) {}
  }

  func testOnlyAFocusMoveWithAHeadingCountsAsActing() {
    for heading: UIFocusHeading in [.up, .down, .left, .right, .next, .previous] {
      XCTAssertTrue(PressObserver.countsAsActing(heading), "\(heading)")
    }
    XCTAssertFalse(PressObserver.countsAsActing([]))
  }
}
