import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class ReturningTests: XCTestCase {
  typealias Feed = ManifestFeed

  func testReturningWithALiveVideoWhileARecordingWasPausedStartsTheLiveVideo() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    fixture.model.scenePhaseChanged(.background)
    fixture.serve(Feed.data([Feed.live("now")]))
    fixture.model.scenePhaseChanged(.active)
    let ok = await waitUntil { fixture.model.openingStill?.id == "now" }
    XCTAssertTrue(ok)
    XCTAssertEqual(fixture.bin.players.count, 2)
    XCTAssertTrue(fixture.bin.players[0].isClosed)
  }

  func testReturningToALiveVideoStillLiveKeepsItAndJumpsToTheLiveEdge() async throws {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data([Feed.live("now")]))
    fixture.model.start()
    var ok = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(ok)
    guard case let .player(before, _) = fixture.model.screen else { return XCTFail("not playing") }
    let player = fixture.bin.players[0]
    player.seekableRange = 100 ... 300
    player.state = .playing
    fixture.model.scenePhaseChanged(.background)
    XCTAssertEqual(player.state, .paused, "the video kept playing in the background")
    fixture.model.scenePhaseChanged(.active)
    ok = await waitUntil { player.seekTargets.last == 300 }
    XCTAssertTrue(ok)
    XCTAssertEqual(player.state, .playing)
    guard case let .player(after, _) = fixture.model.screen else { return XCTFail("left the player") }
    XCTAssertTrue(before === after)
    XCTAssertEqual(fixture.bin.players.count, 1)
  }

  func testReturningWithNothingLiveShowsTheListFocusedOnTheVideoThatWasOpen() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    fixture.model.scenePhaseChanged(.background)
    fixture.model.scenePhaseChanged(.active)
    let ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok)
    guard case let .gallery(focus) = fixture.model.screen else { return XCTFail("not in the list") }
    XCTAssertEqual(focus, .video(Video.recorded.id))
  }

  func testReturningWithoutAConnectionLeavesTheScreenAlone() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    fixture.reachability.set(isOnline: false)
    let noticed = await waitUntil { if case .noConnection = fixture.catalog.state { true } else { false } }
    XCTAssertTrue(noticed)
    fixture.model.scenePhaseChanged(.background)
    fixture.model.scenePhaseChanged(.active)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "player")
  }

  func testARequestMadeWhileTheReturnWaitsIsNotUndone() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    fixture.model.scenePhaseChanged(.background)
    fixture.fetcher.reply(.hang)
    fixture.model.scenePhaseChanged(.active)
    let waiting = await waitUntil { fixture.fetcher.pendingRequests == 1 }
    XCTAssertTrue(waiting)
    fixture.model.handle(.leavePlayer(alert: nil))
    fixture.answer(Feed.data([Feed.live("now"), Feed.video("old")]))
    let returned = await waitUntil { !fixture.model.isReturning }
    XCTAssertTrue(returned)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "gallery", "the return rules replaced what the viewer chose")
    XCTAssertEqual(fixture.bin.players.count, 1)
  }
}
