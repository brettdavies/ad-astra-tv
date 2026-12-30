import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class OpeningStillTests: XCTestCase {
  typealias Feed = ManifestFeed

  private struct Opened {
    let fixture: AppFixture
    let model: PlayerModel
    let first: FakePlayer
  }

  private func openLiveUnderTheStill() async throws -> Opened {
    ProbeFeature.reset()
    addTeardownBlock { @MainActor in ProbeFeature.reset() }
    let fixture = try AppFixture(featureTypes: [ProbeFeature.self], test: self)
    fixture.serve(Feed.data([Feed.live("now")]))
    fixture.model.start()
    let ok = await waitUntil { fixture.model.openingStill != nil }
    XCTAssertTrue(ok, "the still did not show")
    guard case let .player(model) = fixture.model.screen else {
      struct NotPlaying: Error {}
      throw NotPlaying()
    }
    return Opened(fixture: fixture, model: model, first: fixture.bin.players[0])
  }

  private func waiting() -> FakePlayer {
    let player = FakePlayer()
    player.state = .waiting
    return player
  }

  func testBackWhileTheStillIsUpOpensTheGalleryOnThatVideoAndClosesItsPlayer() async throws {
    let opened = try await openLiveUnderTheStill()
    XCTAssertNotNil(opened.fixture.model.openingStill)
    opened.model.backPressed()
    let ok = await waitUntil { opened.fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok, "Back under the still did not reach the Gallery")
    guard case .gallery = opened.fixture.model.screen else { return XCTFail("not the Gallery") }
    let focus = opened.fixture.model.returnFocus
    XCTAssertEqual(focus, .video(opened.model.video.id))
    XCTAssertTrue(opened.first.isClosed, "the player stayed open")
    XCTAssertNil(opened.fixture.model.openingStill)
  }

  func testTheStillGoesWhenAReplacementShowsItsFirstFrame() async throws {
    let opened = try await openLiveUnderTheStill()
    let second = waiting()
    opened.model.swapPlayer(to: second)
    await settle()
    XCTAssertNotNil(opened.fixture.model.openingStill, "the still left before the replacement showed a frame")

    second.send(.firstFrame)
    let ok = await waitUntil { opened.fixture.model.openingStill == nil }
    XCTAssertTrue(ok, "the still stayed after the replacement showed its first frame")
  }

  func testTheStillStaysAfterASwapWithNoFirstFrameAndAddsNoTimer() async throws {
    let opened = try await openLiveUnderTheStill()
    await settle()
    let sleepers = opened.fixture.time.pendingSleepers
    opened.model.swapPlayer(to: waiting())
    await settle()
    XCTAssertNotNil(opened.fixture.model.openingStill)
    XCTAssertEqual(opened.fixture.time.pendingSleepers, sleepers, "the swap left a timer behind")
  }

  func testTheStillGoesAtOnceWhenTheReplacementWasPlayingBeforeTheSwap() async throws {
    let opened = try await openLiveUnderTheStill()
    let second = FakePlayer()
    second.state = .playing
    opened.model.swapPlayer(to: second)
    let ok = await waitUntil { opened.fixture.model.openingStill == nil }
    XCTAssertTrue(ok, "the still stayed over a player that was already playing")
  }

  func testTheStillGoesWhenTheReplacementReportsPlayingAfterTheSwap() async throws {
    let opened = try await openLiveUnderTheStill()
    let second = waiting()
    opened.model.swapPlayer(to: second)
    await settle()
    second.send(.state(.playing))
    let ok = await waitUntil { opened.fixture.model.openingStill == nil }
    XCTAssertTrue(ok)
  }

  func testPlayingAloneDoesNotTakeDownTheStillOverTheVideoItOpenedWith() async throws {
    let opened = try await openLiveUnderTheStill()
    opened.first.send(.state(.playing))
    await settle()
    XCTAssertNotNil(opened.fixture.model.openingStill)
    opened.first.send(.firstFrame)
    let ok = await waitUntil { opened.fixture.model.openingStill == nil }
    XCTAssertTrue(ok)
  }

  func testALateEventOfTheFirstPlayerChangesNothing() async throws {
    let opened = try await openLiveUnderTheStill()
    opened.first.send(.failed("late"))
    opened.first.send(.firstFrame)
    opened.model.swapPlayer(to: waiting())
    await settle()
    XCTAssertNotNil(opened.fixture.model.openingStill, "a late event of the replaced player took the still down")
  }

  func testEventsThatEndWithoutAFirstFrameTakeTheStillDown() async throws {
    let opened = try await openLiveUnderTheStill()
    opened.first.close()
    var ok = await waitUntil { opened.fixture.model.openingStill == nil }
    XCTAssertTrue(ok, "the opening video's events ended and the still stayed")

    let swapped = try await openLiveUnderTheStill()
    let second = waiting()
    swapped.model.swapPlayer(to: second)
    await settle()
    XCTAssertNotNil(swapped.fixture.model.openingStill)
    second.close()
    ok = await waitUntil { swapped.fixture.model.openingStill == nil }
    XCTAssertTrue(ok, "the replacement's events ended and the still stayed")
  }

  func testEachNewSwapIsFollowed() async throws {
    let opened = try await openLiveUnderTheStill()
    let second = waiting()
    let third = waiting()
    opened.model.swapPlayer(to: second)
    await settle()
    opened.model.swapPlayer(to: third)
    await settle()
    XCTAssertNotNil(opened.fixture.model.openingStill)
    second.send(.firstFrame)
    await settle()
    XCTAssertNotNil(opened.fixture.model.openingStill, "a replaced player's first frame took the still down")
    third.send(.firstFrame)
    let ok = await waitUntil { opened.fixture.model.openingStill == nil }
    XCTAssertTrue(ok)
  }

  func testACoverTakesTheStillDownEvenWithNoFirstFrame() async throws {
    let opened = try await openLiveUnderTheStill()
    let second = waiting()
    opened.model.swapPlayer(to: second)
    await settle()
    XCTAssertNotNil(opened.fixture.model.openingStill)
    ProbeFeature.offer.cover = AnyView(Text("Reconnecting"))
    second.send(.state(.waiting))
    let ok = await waitUntil { opened.fixture.model.openingStill == nil }
    XCTAssertTrue(ok, "the still hid the cover")
    XCTAssertNotNil(opened.model.cover)
  }

  func testLeavingDuringTheWaitClosesBothPlayers() async throws {
    let opened = try await openLiveUnderTheStill()
    let second = waiting()
    opened.model.swapPlayer(to: second)
    await settle()
    opened.fixture.model.handle(.leavePlayer(alert: nil))
    XCTAssertTrue(opened.first.isClosed)
    XCTAssertTrue(second.isClosed)
    XCTAssertNil(opened.fixture.model.openingStill)
    second.send(.firstFrame)
    await settle()
    XCTAssertEqual(opened.fixture.model.screen.name, "gallery")
  }
}
