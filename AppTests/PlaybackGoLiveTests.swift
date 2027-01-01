import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class PlaybackGoLiveTests: XCTestCase {
  private static let recordedStream = PlaybackManifest.address("recorded")
  private static let otherStream = PlaybackManifest.address("other")

  private func entries(other: String?, newer: String? = nil) -> [PlaybackManifest.Entry] {
    var list = [
      PlaybackManifest.Entry(id: "recorded", state: "ended", stream: Self.recordedStream),
      PlaybackManifest.Entry(id: "other", state: other, stream: Self.otherStream, age: 100),
    ]
    if let newer {
      list.append(PlaybackManifest.Entry(id: "newer", state: newer, stream: PlaybackManifest.address("newer"), age: 5))
    }
    return list
  }

  private func openedRecording() async throws -> PlaybackFixture {
    let fixture = try PlaybackFixture.make(featureTypes: [GoLiveOffer.self], test: self)
    await fixture.publish(entries(other: "ended", newer: "ended"), started: false)
    fixture.startAndAttach()
    return fixture
  }

  func testSomethingGoingLiveOffersWatchLiveWithKeepWatchingLastAndLeavesAfterFifteenSeconds() async throws {
    let fixture = try await openedRecording()
    await fixture.publish(entries(other: "live", newer: "ended"), started: true)
    XCTAssertEqual(fixture.contextual, ["Watch Live", "Keep Watching"])
    XCTAssertTrue(fixture.overlayShown)
    await fixture.tick(14)
    XCTAssertEqual(fixture.contextual.count, 2)
    await fixture.tick()
    XCTAssertEqual(fixture.contextual, [])
    XCTAssertFalse(fixture.overlayShown)
  }

  func testWatchLiveOpensTheBroadcastWithoutAnOpeningOffer() async throws {
    let fixture = try await openedRecording()
    await fixture.publish(entries(other: "live", newer: "ended"), started: true)
    try trigger(XCTUnwrap(fixture.surface.contextualActions.first))
    XCTAssertEqual(fixture.watched.map(\.video.id), ["other"])
    XCTAssertEqual(fixture.watched.first?.options.showsOffer, false)
  }

  func testKeepWatchingTakesTheOfferAndChangesNothingElse() async throws {
    let fixture = try await openedRecording()
    await fixture.publish(entries(other: "live", newer: "ended"), started: true)
    let keep = try XCTUnwrap(fixture.surface.contextualActions.last)
    XCTAssertEqual(keep.title, "Keep Watching")
    trigger(keep)
    XCTAssertEqual(fixture.contextual, [])
    XCTAssertFalse(fixture.overlayShown)
    XCTAssertEqual(fixture.requests.leaves, 0)
    XCTAssertTrue(fixture.watched.isEmpty)
    XCTAssertEqual(fixture.infoTitles, ["Watch Live"])
  }

  func testSeveralGoingLiveTogetherOfferTheNewestOne() async throws {
    let fixture = try await openedRecording()
    await fixture.publish(entries(other: "live", newer: "live"), started: true)
    try trigger(XCTUnwrap(fixture.surface.contextualActions.first))
    XCTAssertEqual(fixture.watched.map(\.video.id), ["newer"])
  }

  func testBackDropsTheOfferAndTheSameBroadcastIsNotOfferedAgain() async throws {
    let fixture = try await openedRecording()
    await fixture.publish(entries(other: "live", newer: "ended"), started: true)
    fixture.model.backPressed()
    XCTAssertEqual(fixture.contextual, [])
    XCTAssertEqual(fixture.requests.leaves, 0)
    await fixture.publish(entries(other: "ended", newer: "ended"), started: true)
    await fixture.publish(entries(other: "live", newer: "ended"), started: true)
    await fixture.tick()
    XCTAssertEqual(fixture.contextual, [])
  }

  func testTheOfferIgnoresTheVideoBeingWatched() async throws {
    let fixture = try await openedRecording()
    var list = entries(other: "ended", newer: "ended")
    list[0].state = "live"
    await fixture.publish(list, started: true)
    await fixture.tick()
    XCTAssertEqual(fixture.contextual, [])
  }

  func testTheOfferIsWithdrawnWhenTheBroadcastEnds() async throws {
    let fixture = try await openedRecording()
    await fixture.publish(entries(other: "live", newer: "ended"), started: true)
    XCTAssertEqual(fixture.contextual.count, 2)
    await fixture.publish(entries(other: "ended", newer: "ended"), started: true)
    XCTAssertEqual(fixture.contextual, [])
    XCTAssertFalse(fixture.overlayShown)
  }

  func testWithoutAConnectionTheOfferAndTheBarDropWatchLiveUntilItReturns() async throws {
    let fixture = try await openedRecording()
    let live = entries(other: "live", newer: "ended")
    await fixture.publish(live, started: true)
    XCTAssertEqual(fixture.contextual, ["Watch Live", "Keep Watching"])
    fixture.reachability.set(isOnline: false)
    await fixture.tick()
    XCTAssertEqual(fixture.contextual, [], "the offer stayed")
    XCTAssertFalse(fixture.overlayShown)
    XCTAssertEqual(fixture.infoTitles, [], "the panel kept its button")
    XCTAssertTrue(fixture.surface.transportBarCustomMenuItems.isEmpty, "the bar kept its button")
    fixture.reachability.set(isOnline: true)
    await fixture.publish(live, started: true)
    await fixture.tick()
    XCTAssertEqual(fixture.infoTitles, ["Watch Live"], "the button did not return")
  }

  func testWhileAnotherBroadcastIsLiveWatchLiveStaysInTheInfoPanelAndTheBar() async throws {
    let fixture = try await openedRecording()
    XCTAssertEqual(fixture.infoTitles, [])
    await fixture.publish(entries(other: "live", newer: "ended"), started: true)
    await fixture.tick(20)
    XCTAssertEqual(fixture.contextual, [])
    XCTAssertEqual(fixture.infoTitles, ["Watch Live"])
    XCTAssertEqual(fixture.surface.transportBarCustomMenuItems.count, 1)
    try trigger(XCTUnwrap(fixture.surface.infoViewActions.first))
    XCTAssertEqual(fixture.watched.map(\.video.id), ["other"])
  }

  func testInALivestreamTheBarKeepsWatchLiveForASecondOneAfterItsOfferHasGone() async throws {
    let fixture = try PlaybackFixture.make(video: .live, featureTypes: [LiveOffer.self, GoLiveOffer.self], test: self)
    let own = PlaybackManifest.Entry(id: "live", state: "live", stream: PlaybackManifest.address("live"))
    func other(_ state: String) -> PlaybackManifest.Entry {
      PlaybackManifest.Entry(id: "other", state: state, stream: Self.otherStream, age: 100)
    }
    await fixture.publish([own, other("ended")], started: false)
    fixture.startAndAttach()
    await fixture.publish([own, other("live")], started: true)
    await fixture.tick(20)
    XCTAssertEqual(fixture.contextual, [])
    XCTAssertEqual(fixture.infoTitles, ["Watch from Start"], "the panel got a button of the second livestream")
    XCTAssertEqual(fixture.surface.transportBarCustomMenuItems.count, 1)
    try trigger(XCTUnwrap(fixture.surface.transportBarCustomMenuItems.first as? UIAction))
    XCTAssertEqual(fixture.watched.map(\.video.id), ["other"])
  }

  func testBehindTheEdgeOfALivestreamWatchLiveStaysTheWayToItsEdgeWithASecondOneOn() async throws {
    let fixture = try PlaybackFixture.make(video: .live, featureTypes: [LiveOffer.self, GoLiveOffer.self], test: self)
    let own = PlaybackManifest.Entry(id: "live", state: "live", stream: PlaybackManifest.address("live"))
    let other = PlaybackManifest.Entry(id: "other", state: "live", stream: Self.otherStream, age: 100)
    await fixture.publish([own, other], started: false)
    fixture.player.seekableRange = 0 ... 720
    fixture.player.position = 0
    fixture.startAndAttach()
    await fixture.tick(20)
    XCTAssertEqual(fixture.infoTitles, ["Watch Live", "Watch from Start"])
    XCTAssertEqual(fixture.surface.transportBarCustomMenuItems.count, 1)
    try trigger(XCTUnwrap(fixture.surface.transportBarCustomMenuItems.first as? UIAction))
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [720])
    XCTAssertTrue(fixture.watched.isEmpty)
  }

  func testAnOpeningOfferGivesWayWhenAnotherBroadcastGoesLive() async throws {
    let fixture = try PlaybackFixture.make(
      video: .live, featureTypes: [LiveOffer.self, GoLiveOffer.self], test: self
    )
    let own = PlaybackManifest.Entry(id: "live", state: "live", stream: PlaybackManifest.address("live"))
    func other(_ state: String) -> PlaybackManifest.Entry {
      PlaybackManifest.Entry(id: "other", state: state, stream: Self.otherStream, age: 100)
    }
    await fixture.publish([own, other("ended")], started: false)
    fixture.startAndAttach()
    await fixture.tick()
    XCTAssertEqual(fixture.contextual, ["Watch from Start", "Keep Watching"])
    await fixture.publish([own, other("live")], started: true)
    XCTAssertEqual(fixture.contextual, ["Watch Live", "Keep Watching"])
  }

  func testAHeldBackOfferWaitsForTheVideoToPlay() async throws {
    let fixture = try await openedRecording()
    fixture.player.pause()
    await fixture.publish(entries(other: "live", newer: "ended"), started: true)
    XCTAssertEqual(fixture.contextual, [])
    await fixture.tick(30)
    XCTAssertEqual(fixture.contextual, [])
    fixture.player.play()
    await fixture.tick()
    XCTAssertEqual(fixture.contextual.count, 2)
  }
}
