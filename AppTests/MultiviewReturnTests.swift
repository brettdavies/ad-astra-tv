import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MultiviewReturnTests: XCTestCase {
  typealias Feed = ManifestFeed

  private func inTheSplit(_ count: Int) async throws -> AppFixture {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data((1 ... count).map { Feed.live("v\($0)", minutesAgo: Double($0) * 10) }))
    fixture.model.start()
    let ok = await waitUntil { fixture.model.screen.name == "multiview" }
    XCTAssertTrue(ok, "the split did not open")
    return fixture
  }

  private func openPlayers(_ fixture: AppFixture) -> Int {
    fixture.bin.players.filter { !$0.isClosed }.count
  }

  private func origin(of fixture: AppFixture) throws -> Origin {
    guard case let .player(_, origin) = fixture.model.screen else {
      XCTFail("not in a player")
      throw CancellationError()
    }
    return origin
  }

  func testBackWithOneRecordingReturnsToThePlayerItCameFromAtTheSpotItReached() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.allVideos)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    let origin = try origin(of: fixture)
    XCTAssertEqual(origin, .allVideos)
    fixture.model.handle(.multiview(.with(.recorded)))
    XCTAssertEqual(fixture.model.screen.name, "multiview")
    let tile = try XCTUnwrap(fixture.model.multiview?.tile(Video.recorded.id))
    try XCTUnwrap(tile.player as? FakePlayer).position = 90
    fixture.model.exitPressedOnSplit()
    guard case let .player(player, back) = fixture.model.screen else { return XCTFail("not back in the player") }
    XCTAssertEqual(player.video.id, Video.recorded.id)
    XCTAssertEqual(back, origin)
    XCTAssertNil(fixture.model.multiview)
    let reopened = try XCTUnwrap(fixture.bin.players.last)
    player.start()
    reopened.send(.ready)
    let moved = await waitUntil { reopened.seekTargets == [90] }
    XCTAssertTrue(moved, "the player did not open at the spot the picture reached")
    XCTAssertEqual(openPlayers(fixture), 1)
  }

  func testTheSplitOpenedFromARecordingUnderAMinuteInCarriesOnAtTheSpotThePlayerReached() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    let playing = try XCTUnwrap(fixture.bin.players.last)
    playing.position = 40
    fixture.model.handle(.multiview(.with(.recorded)))
    let tile = try XCTUnwrap(fixture.model.multiview?.tile(Video.recorded.id))
    let carried = await waitUntil { (tile.player as? FakePlayer)?.seekTargets == [40] }
    XCTAssertTrue(carried, "the picture did not carry on at the spot the player reached")
  }

  func testBackWithOneVideoThatWasNeverInAPlayerGoesToTheList() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.multiview(.with(.recorded)))
    XCTAssertEqual(fixture.model.screen.name, "multiview")
    fixture.model.exitPressedOnSplit()
    XCTAssertEqual(fixture.model.screen.name, "gallery")
    XCTAssertEqual(openPlayers(fixture), 0)
  }

  func testBackAfterRemovingDownToOneReturnsToThePlayerTheSplitWasOpenedFrom() async throws {
    let fixture = try await inTheSplit(2)
    fixture.model.handle(.gallery(focus: nil))
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    let origin = try origin(of: fixture)
    fixture.model.handle(.multiview(.with(.recorded)))
    let multiview = try XCTUnwrap(fixture.model.multiview)
    XCTAssertEqual(multiview.tiles.count, 3)
    multiview.openControls(.first)
    for id in ["v1", "v2"] {
      multiview.moved(to: id)
      multiview.perform(.remove)
    }
    XCTAssertEqual(multiview.tiles.map(\.id), [Video.recorded.id])
    fixture.model.exitPressedOnSplit()
    guard case let .player(player, back) = fixture.model.screen else { return XCTFail("not back in the player") }
    XCTAssertEqual(player.video.id, Video.recorded.id)
    XCTAssertEqual(back, origin)
    XCTAssertEqual(openPlayers(fixture), 1)
  }

  func testBackWithTwoPicturesAndTheControlsOpenClosesTheControlsBeforeLeaving() async throws {
    let fixture = try await inTheSplit(3)
    let multiview = try XCTUnwrap(fixture.model.multiview)
    multiview.downPressed(on: "v3")
    XCTAssertTrue(multiview.controls.isOpen)
    fixture.model.exitPressedOnSplit()
    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertFalse(multiview.controls.isOpen)
    XCTAssertEqual(openPlayers(fixture), 3)
    fixture.model.exitPressedOnSplit()
    XCTAssertEqual(fixture.model.screen.name, "gallery")
    XCTAssertEqual(openPlayers(fixture), 0)
  }

  func testBackWithOneLiveVideoReturnsToItsPlayerWithNoPlaceToResumeAt() async throws {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data([Feed.live("v1")]))
    fixture.model.start()
    let ok = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(ok, "the only live video did not open")
    let origin = try origin(of: fixture)
    fixture.model.handle(.multiview(.live(soundOn: nil)))
    XCTAssertEqual(fixture.model.multiview?.tiles.map(\.id), ["v1"])
    fixture.model.exitPressedOnSplit()
    guard case let .player(player, back) = fixture.model.screen else { return XCTFail("not back in the player") }
    XCTAssertEqual(player.video.id, "v1")
    XCTAssertEqual(back, origin)
    let reopened = try XCTUnwrap(fixture.bin.players.last)
    player.start()
    reopened.send(.ready)
    await settle()
    XCTAssertTrue(reopened.seekTargets.isEmpty, "a live video was moved to a place")
  }
}
