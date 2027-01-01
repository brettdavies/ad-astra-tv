import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import UIKit
import XCTest

@MainActor
final class EarlyVideoTests: XCTestCase {
  /// The page of a video with a saved place, just opened.
  private func onThePage() async throws -> (fixture: AppFixture, video: Video) {
    let fixture = try await AppFixture.inTheList(test: self)
    let video = try XCTUnwrap(fixture.catalog.state.catalog?.videos.first)
    fixture.model.services.savedPlaces.save(300, for: video.id)
    fixture.model.openPage(of: video)
    return (fixture, video)
  }

  private func stay(_ fixture: AppFixture) async -> FakePlayer? {
    await settle()
    await fixture.advance(by: EarlyVideo.delay)
    await settle()
    return fixture.bin.players.last
  }

  func testAPageThatStaysOpenLoadsItsVideoPausedAtItsPlaceWithLittleData() async throws {
    let (fixture, video) = try await onThePage()
    await settle()
    await fixture.advance(by: EarlyVideo.delay / 2)
    fixture.model.goBack()
    await fixture.advance(by: 1)
    await settle()
    XCTAssertTrue(fixture.bin.players.isEmpty, "a page passed through loaded its video")

    fixture.model.openPage(of: video)
    let stayed = await stay(fixture)
    let player = try XCTUnwrap(stayed, "the page loaded nothing")
    player.send(.ready)
    await settle()
    XCTAssertEqual(player.loaded?.url, video.playbackURLs.first)
    XCTAssertEqual(player.seekTargets, [300])
    XCTAssertEqual(player.forwardBuffer, EarlyVideo.buffer)
    XCTAssertFalse(player.wantsToPlay)
  }

  func testPlayTakesTheLoadedVideoOverAndWatchFromStartLoadsItsOwn() async throws {
    for (button, takesOver) in [(MissionButton.first, true), (.fromStart, false)] {
      let (fixture, _) = try await onThePage()
      let stayed = await stay(fixture)
      let early = try XCTUnwrap(stayed)
      early.send(.ready)
      await settle()

      fixture.model.press(button)
      guard case let .player(model) = fixture.model.screen else { return XCTFail(fixture.model.screen.name) }
      XCTAssertEqual(model.player === early, takesOver, "\(button)")
      XCTAssertEqual(fixture.openPlayers, 1, "\(button)")
      XCTAssertEqual(model.player.forwardBuffer, 0)
      fixture.model.goBack()
      XCTAssertEqual(fixture.openPlayers, 0, "\(button)")
    }
  }

  func testWhateverTakesThePageOffTheScreenClosesItsVideo() async throws {
    let ways: [(String, @MainActor (AppFixture) -> Void)] = [
      ("Back", { $0.model.goBack() }),
      ("Multiview", { $0.model.press(.multiview) }),
      ("leaving the app", { $0.model.scenePhaseChanged(.background) }),
      ("short memory", { _ in
        NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
      }),
    ]
    for (name, leave) in ways {
      let (fixture, _) = try await onThePage()
      let stayed = await stay(fixture)
      let early = try XCTUnwrap(stayed)
      leave(fixture)
      let closed = await waitUntil { early.isClosed }
      XCTAssertTrue(closed, "\(name) left the video loaded")
    }
  }

  func testThePageLoadsItsVideoAgainWhenTheViewerReturns() async throws {
    let (fixture, _) = try await onThePage()
    let stayed = await stay(fixture)
    let early = try XCTUnwrap(stayed)
    fixture.model.scenePhaseChanged(.background)
    fixture.model.scenePhaseChanged(.active)
    let next = await stay(fixture)
    XCTAssertFalse(next === early)
    XCTAssertEqual(next?.isClosed, false)
  }

  func testAFailedLoadIsDroppedAndPlayLoadsAnew() async throws {
    let (fixture, _) = try await onThePage()
    let stayed = await stay(fixture)
    let early = try XCTUnwrap(stayed)
    early.send(.failed("bad"))
    let closed = await waitUntil { early.isClosed }
    XCTAssertTrue(closed)
    XCTAssertNil(fixture.model.alert)

    fixture.model.press(.first)
    guard case let .player(model) = fixture.model.screen else { return XCTFail(fixture.model.screen.name) }
    XCTAssertFalse(model.player === early)
  }

  func testALivestreamIsNeverLoadedEarly() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.early.show(.live)
    let player = await stay(fixture)
    XCTAssertNil(player)
  }
}
