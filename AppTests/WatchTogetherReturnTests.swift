import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import UIKit
import XCTest

@MainActor
final class WatchTogetherReturnTests: XCTestCase {
  private let place = 123.0

  private func rig(extra: [[String: Any]] = [], extraLaunches: [[String: Any]] = []) async throws -> WatchTogetherRig {
    let rig = try WatchTogetherRig(
      videos: WatchTogetherRig.videos + extra, launches: WatchTogetherRig.launches + extraLaunches, test: self
    )
    await rig.start()
    return rig
  }

  private func openPage(_ rig: WatchTogetherRig, from origin: Origin = .gallery, play id: String = "a") async throws {
    try await rig.watch(id, from: origin)
    rig.fakePlayer?.duration = 3600
    rig.fakePlayer?.position = place
    let action = try XCTUnwrap(rig.watchTogether?.children.first as? UIAction)
    action.performWithSender(nil, target: nil)
    let shown = await waitUntil { rig.model.screen.name == "launchTogether" }
    XCTAssertTrue(shown, "the page did not open; screen \(rig.model.screen.name)")
  }

  private func assertVideo(
    _ rig: WatchTogetherRig, _ id: String, origin: Origin, startAt: Double?, file: StaticString = #filePath,
    line: UInt = #line
  ) {
    guard case let .player(model, shownOrigin) = rig.model.screen else {
      return XCTFail("not on a player: \(rig.model.screen.name)", file: file, line: line)
    }
    XCTAssertEqual(model.video.id, id, file: file, line: line)
    XCTAssertEqual(shownOrigin, origin, file: file, line: line)
    XCTAssertEqual(model.options.startAt, startAt, file: file, line: line)
    XCTAssertNil(rig.model.together, "the page's model stayed", file: file, line: line)
  }

  func testTheButtonOpensThePageWithThisLaunchChosen() async throws {
    let rig = try await rig()

    try await openPage(rig, play: "b")

    XCTAssertEqual(rig.model.together?.choices.ids, ["b"])
    XCTAssertEqual(rig.model.togetherPlan?.chosen.map(\.id), ["b"])
    XCTAssertFalse(rig.model.together?.hasStarted ?? true, "focus would go to Start, not to the first still")
  }

  func testTheListShowsTheLaunchEvenWhenRecentDoesNotHoldIt() async throws {
    let old = ManifestFeed.video("old", minutesAgo: 60 * 24 * 400, launchID: "launch-old")
    let oldLaunch: [String: Any] = [
      "id": "launch-old", "title": "Launch old", "url": WatchTogetherRig.address("old").absoluteString,
      "liftoffSignedOff": true,
    ]
    let rig = try await rig(extra: [old], extraLaunches: [oldLaunch])

    try await openPage(rig, play: "old")

    let together = try XCTUnwrap(rig.model.together)
    let page = rig.model.services.togetherPage(together.choice, at: rig.model.services.time.now, calendar: .current)
    XCTAssertFalse(page.videos.contains { $0.id == "old" }, "Recent holds it, so this checks nothing")
    XCTAssertEqual(rig.model.togetherPlan?.chosen.map(\.id), ["old"])
  }

  func testAnOlderBroadcastOfTheLaunchChoosesTheOneThePageLists() async throws {
    let twin = ManifestFeed.video("twin", minutesAgo: 5000, launchID: "launch-a")
    let rig = try await rig(extra: [twin])

    try await openPage(rig, play: "twin")

    XCTAssertEqual(rig.model.together?.choices.ids, ["a"])
    XCTAssertEqual(rig.model.together?.playerReturn?.video.id, "twin", "Back must return to the video watched")
  }

  func testBackFromThePageReturnsToTheVideoAtItsPlaceFromTheGallery() async throws {
    let rig = try await rig()
    try await openPage(rig)

    rig.model.leaveTogetherPage()

    assertVideo(rig, "a", origin: .gallery, startAt: place)
  }

  func testASecondBackFromThePageAfterTheVideoReopenedLeavesTheVideoShowing() async throws {
    let rig = try await rig()
    try await openPage(rig)
    rig.model.leaveTogetherPage()
    assertVideo(rig, "a", origin: .gallery, startAt: place)

    rig.model.leaveTogetherPage()

    assertVideo(rig, "a", origin: .gallery, startAt: place)
  }

  func testBackFromThePageWhileTheReturnWaitsKeepsTheVideo() async throws {
    let rig = try await rig()
    try await openPage(rig)
    rig.model.scenePhaseChanged(.background)
    rig.fixture.fetcher.reply(.hang)
    rig.model.scenePhaseChanged(.active)

    rig.model.leaveTogetherPage()
    rig.fixture.answer(WatchTogetherRig.data)
    let finished = await waitUntil { rig.model.returning == nil }

    XCTAssertTrue(finished, "the return did not finish")
    XCTAssertEqual(rig.model.screen.name, "player", "the return replaced the video")
  }

  func testThePlaceIsSavedOnLeavingTheVideo() async throws {
    let rig = try await rig()
    try await rig.watch("a")
    rig.fakePlayer?.duration = 3600
    rig.fakePlayer?.position = place
    rig.fakePlayer?.play()
    await rig.tick(Int(PlaceKeeper.saveInterval))
    let leftAt = place + 7
    rig.fakePlayer?.position = leftAt
    let action = try XCTUnwrap(rig.watchTogether?.children.first as? UIAction)

    action.performWithSender(nil, target: nil)
    let shown = await waitUntil { rig.model.screen.name == "launchTogether" }

    XCTAssertTrue(shown, "the page did not open")
    XCTAssertEqual(rig.model.services.savedPlaces.place(for: "a") ?? -1, leftAt, accuracy: 0.5)
  }

  func testBackFromThePageReturnsToTheVideoFromAllVideosAndTheMenusAreKept() async throws {
    let rig = try await rig()
    rig.model.handle(.allVideos)
    rig.model.launchChoice = LaunchChoice(rocket: .falcon9)
    try await openPage(rig, from: .allVideos)

    rig.model.leaveTogetherPage()

    assertVideo(rig, "a", origin: .allVideos, startAt: place)
    XCTAssertEqual(rig.model.launchChoice, LaunchChoice(rocket: .falcon9), "the menus were reset")
    rig.model.handle(.leavePlayer(alert: nil))
    XCTAssertEqual(rig.model.screen.name, "allVideos")
    XCTAssertEqual(rig.model.launchChoice, LaunchChoice(rocket: .falcon9))
  }

  func testAVideoSeenFromTheStartComesBackFromTheStart() async throws {
    let rig = try await rig()
    try await rig.watch("a")
    let action = try XCTUnwrap(rig.watchTogether?.children.first as? UIAction)
    action.performWithSender(nil, target: nil)
    _ = await waitUntil { rig.model.screen.name == "launchTogether" }

    rig.model.leaveTogetherPage()

    assertVideo(rig, "a", origin: .gallery, startAt: nil)
  }

  func testThePlayersOwnBackStillLeadsToTheGalleryAfterTheRoundTrip() async throws {
    let rig = try await rig()
    try await openPage(rig)
    rig.model.leaveTogetherPage()

    rig.model.handle(.leavePlayer(alert: nil))

    XCTAssertEqual(rig.model.screen.name, "gallery")
  }

  func testAfterStartAndBackThePageStillLeadsBackToTheVideo() async throws {
    let rig = try await rig()
    try await openPage(rig)
    rig.model.together?.press("b")
    rig.model.startTogether()
    let up = await waitUntil { rig.model.multiview?.tiles.count == 2 }
    XCTAssertTrue(up, "the pictures did not open")

    rig.model.exitPressedOnSplit()
    XCTAssertEqual(rig.model.screen.name, "launchTogether")
    rig.model.leaveTogetherPage()

    assertVideo(rig, "a", origin: .gallery, startAt: place)
  }

  func testAPageOpenedFromTheGalleryCardStillLeadsToTheGallery() async throws {
    let rig = try await rig()
    rig.model.handle(.launchTogether)

    rig.model.leaveTogetherPage()

    XCTAssertEqual(rig.model.screen.name, "gallery")
  }
}
