import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class SplitKeptTests: XCTestCase {
  typealias Feed = ManifestFeed

  private let watching = WatchOptions(showsOffer: false)

  private func inTheSplit(_ count: Int) async throws -> AppFixture {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data((1 ... count).map { Feed.live("v\($0)", minutesAgo: Double($0) * 10) }))
    fixture.model.start()
    let ok = await waitUntil { fixture.model.screen.name == "multiview" }
    XCTAssertTrue(ok, "the split did not open")
    return fixture
  }

  private func goLive(_ count: Int, in fixture: AppFixture) async {
    fixture.serve(Feed.data((1 ... count).map { Feed.live("v\($0)", minutesAgo: Double($0) * 10) }))
    await fixture.refreshCatalog()
  }

  private func watchLive(_ id: String, in fixture: AppFixture) throws {
    let video = try XCTUnwrap(fixture.catalog.state.catalog?.videos.first { $0.id == id })
    fixture.model.handle(.watch(video, watching))
  }

  private func fake(_ id: String, in fixture: AppFixture) throws -> FakePlayer {
    try XCTUnwrap(fixture.model.multiview?.tile(id)?.player as? FakePlayer)
  }

  private func open(_ fixture: AppFixture) -> [FakePlayer] {
    fixture.bin.players.filter { !$0.isClosed }
  }

  private func assertKept(_ fixture: AppFixture, under id: String, file: StaticString = #filePath, line: UInt = #line) {
    guard case let .player(model) = fixture.model.screen else {
      return XCTFail("not on a player: \(fixture.model.screen.name)", file: file, line: line)
    }
    XCTAssertEqual(model.video.id, id, file: file, line: line)
    XCTAssertNotNil(fixture.model.multiview, "the split was closed", file: file, line: line)
  }

  func testWatchLiveOnAThirdBroadcastFromAFullScreenPictureJoinsTheSplitWithTheSoundAndFocus() async throws {
    let fixture = try await inTheSplit(2)
    let first = try fake("v1", in: fixture)
    let second = try fake("v2", in: fixture)
    fixture.model.openTile("v1")
    await goLive(3, in: fixture)

    try watchLive("v3", in: fixture)

    XCTAssertEqual(fixture.model.screen.name, "multiview")
    let multiview = try XCTUnwrap(fixture.model.multiview)
    XCTAssertEqual(multiview.tiles.map(\.id), ["v1", "v2", "v3"])
    XCTAssertEqual(multiview.soundID, "v3")
    XCTAssertEqual(multiview.focusRequest?.target, .tile("v3"))
    XCTAssertFalse(first.isClosed || second.isClosed, "a picture was closed")
    XCTAssertNil(multiview.fullScreenID)
    fixture.model.exitPressedOnSplit()
    XCTAssertEqual(fixture.model.screen.name, "gallery")
    XCTAssertNil(fixture.model.multiview)
  }

  func testWatchLiveWithFourPicturesPlaysFullScreenAndKeepsTheSplitPausedUnderIt() async throws {
    let fixture = try await inTheSplit(4)
    let four = fixture.bin.players
    fixture.model.openTile("v2")
    await goLive(5, in: fixture)

    try watchLive("v5", in: fixture)

    assertKept(fixture, under: "v5")
    XCTAssertEqual(open(fixture).count, 5)
    XCTAssertTrue(four.allSatisfy { !$0.isClosed && !$0.wantsToPlay }, "a picture kept playing under the player")
    XCTAssertEqual(fixture.model.multiview?.soundID, "v2")

    fixture.model.handle(.leavePlayer(alert: nil))

    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertEqual(open(fixture).count, 4)
    XCTAssertTrue(four.allSatisfy(\.wantsToPlay), "a picture stayed paused after Back")
    XCTAssertEqual(fixture.model.multiview?.soundID, "v2")
    XCTAssertEqual(fixture.model.multiview?.focusRequest?.target, .tile("v2"))
    XCTAssertNil(fixture.model.alert)
  }

  func testWatchLiveWithFourRecordingsKeepsTheSplitAndBackStartsThemAgain() async throws {
    let fixture = try AppFixture(test: self)
    let old = (1 ... 4).map { Feed.video("old\($0)", minutesAgo: Double($0) * 100) }
    fixture.serve(Feed.data(old))
    fixture.model.start()
    let listed = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(listed)
    let videos = try old.indices.map { index in
      try XCTUnwrap(fixture.catalog.state.catalog?.videos.first { $0.id == "old\(index + 1)" })
    }
    fixture.model.handle(.multiview(.with(videos[0])))
    for video in videos.dropFirst() { fixture.model.multiview?.addLater(video) }
    let four = fixture.bin.players
    XCTAssertEqual(four.count, 4)
    fixture.model.openTile("old1")
    fixture.serve(Feed.data(old + [Feed.live("now")]))
    await fixture.refreshCatalog()

    try watchLive("now", in: fixture)

    assertKept(fixture, under: "now")
    XCTAssertTrue(four.allSatisfy { !$0.isClosed && !$0.wantsToPlay })
    fixture.model.handle(.leavePlayer(alert: nil))
    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertTrue(four.allSatisfy(\.wantsToPlay))
  }

  func testWatchLiveOnABroadcastThatIsAlreadyAPictureOpensItFullScreen() async throws {
    let fixture = try await inTheSplit(3)
    fixture.model.openTile("v1")

    try watchLive("v2", in: fixture)

    guard case let .player(model) = fixture.model.screen else { return XCTFail("not full screen") }
    XCTAssertEqual(model.video.id, "v2")
    XCTAssertEqual(fixture.model.trail, ["multiview", "player"])
    XCTAssertTrue(model.fromMultiview)
    XCTAssertEqual(fixture.model.multiview?.fullScreenID, "v2")
    XCTAssertEqual(open(fixture).count, 3)
    XCTAssertEqual(fixture.model.multiview?.tiles.count, 3)
  }

  func testWatchLiveOnAPictureThatCannotOpenFullScreenShowsTheSplitFocusedOnIt() async throws {
    let fixture = try await inTheSplit(3)
    let ended = try fake("v2", in: fixture)
    ended.send(.ended)
    await settle()
    fixture.model.openTile("v1")

    try watchLive("v2", in: fixture)

    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertEqual(fixture.model.multiview?.focusRequest?.target, .tile("v2"))
    XCTAssertEqual(open(fixture).count, 3)
  }

  func testEveryPictureEndingWhileTheSplitIsKeptChangesNothingUntilBack() async throws {
    let fixture = try await inTheSplit(4)
    let multiview = try XCTUnwrap(fixture.model.multiview)
    await goLive(5, in: fixture)
    try watchLive("v5", in: fixture)
    var spoken: [String] = []
    multiview.announce = { spoken.append($0) }
    for id in ["v1", "v2", "v3", "v4"] { try fake(id, in: fixture).send(.ended) }
    await settle()

    assertKept(fixture, under: "v5")
    XCTAssertEqual(spoken, [], "the split spoke under the player")

    fixture.model.handle(.leavePlayer(alert: nil))

    XCTAssertEqual(fixture.model.screen.name, "gallery")
    XCTAssertNil(fixture.model.multiview)
    XCTAssertEqual(open(fixture).count, 0)
  }

  func testAVideoThatCannotPlayShowsItsAlertOverTheSplit() async throws {
    let fixture = try await inTheSplit(4)
    await goLive(5, in: fixture)
    try watchLive("v5", in: fixture)
    let video = try XCTUnwrap(fixture.catalog.state.catalog?.videos.first { $0.id == "v5" })

    fixture.model.handle(.leavePlayer(alert: .cannotPlay(video)))

    XCTAssertEqual(fixture.model.screen.name, "multiview")
    guard case .cannotPlay? = fixture.model.alert else { return XCTFail("no alert") }
  }

  func testWatchLiveAgainFromTheKeptPlayerKeepsTheSameSplit() async throws {
    let fixture = try await inTheSplit(4)
    let multiview = try XCTUnwrap(fixture.model.multiview)
    await goLive(6, in: fixture)
    try watchLive("v5", in: fixture)
    let covering = fixture.bin.players[4]

    try watchLive("v6", in: fixture)

    assertKept(fixture, under: "v6")
    XCTAssertTrue(fixture.model.multiview === multiview)
    XCTAssertTrue(covering.isClosed)
    XCTAssertEqual(open(fixture).count, 5)
    XCTAssertTrue(fixture.bin.players.prefix(4).allSatisfy { !$0.wantsToPlay }, "the pictures started and stopped")
    fixture.model.handle(.leavePlayer(alert: nil))
    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertTrue(fixture.bin.players.prefix(4).allSatisfy(\.wantsToPlay))
  }

  func testTheAppReturningWhileTheSplitIsKeptPlaysTheLiveVideoAndLeavesTheSplitPaused() async throws {
    let fixture = try await inTheSplit(4)
    await goLive(5, in: fixture)
    try watchLive("v5", in: fixture)
    let covering = fixture.bin.players[4]
    covering.seekableRange = 100 ... 300
    covering.state = .playing

    fixture.model.scenePhaseChanged(.background)
    fixture.model.scenePhaseChanged(.active)

    let jumped = await waitUntil { covering.seekTargets.last == 300 && covering.wantsToPlay }
    XCTAssertTrue(jumped, "the live video did not play at the live edge")
    assertKept(fixture, under: "v5")
    XCTAssertTrue(fixture.bin.players.prefix(4).allSatisfy { !$0.wantsToPlay }, "the split played under the player")
    fixture.model.handle(.leavePlayer(alert: nil))
    let started = await waitUntil { fixture.bin.players.prefix(4).allSatisfy(\.wantsToPlay) }
    XCTAssertTrue(started, "Back did not start the split")
  }

  func testWatchLiveWithLaunchTogetherOnKeepsTheModeTheClockAndTheChosenLaunches() async throws {
    let rig = try TogetherPageRig(live: true, test: self)
    try rig.serveFiles()
    let multiview = try await rig.opened(choosing: ["a", "b"])
    rig.giveDates(to: ["a", "b"])
    await rig.walk(1)
    XCTAssertTrue(multiview.together.isOn)
    rig.model.openTile("a")
    let clock = try XCTUnwrap(multiview.together.sharedClock)
    let live = try XCTUnwrap(rig.services.catalog.state.catalog?.videos.first { $0.id == "now" })

    rig.model.handle(.watch(live, watching))

    guard case let .player(model) = rig.model.screen else { return XCTFail("not playing") }
    XCTAssertEqual(model.video.id, "now")
    XCTAssertTrue(multiview.together.isOn)
    XCTAssertEqual(rig.model.together?.choices.ids, ["a", "b"])
    rig.model.handle(.leavePlayer(alert: nil))
    XCTAssertEqual(rig.model.screen.name, "multiview")
    XCTAssertTrue(rig.model.multiview === multiview)
    XCTAssertTrue(multiview.together.isOn, "the mode was turned off")
    await rig.walk(1)
    XCTAssertEqual(try XCTUnwrap(multiview.together.sharedClock), clock, accuracy: 2, "the clock moved")
    rig.model.exitPressedOnSplit()
    XCTAssertEqual(rig.model.screen.name, "launchTogether")
    XCTAssertEqual(rig.model.together?.choices.ids, ["a", "b"])
  }
}
