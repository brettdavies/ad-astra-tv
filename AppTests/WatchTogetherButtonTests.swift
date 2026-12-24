import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import UIKit
import XCTest

@MainActor
final class WatchTogetherButtonTests: XCTestCase {
  private func opened(
    videos: [[String: Any]]? = nil, launches: [[String: Any]]? = nil, play id: String = "a"
  ) async throws -> WatchTogetherRig {
    let rig = try WatchTogetherRig(videos: videos, launches: launches, test: self)
    await rig.start()
    try await rig.watch(id)
    return rig
  }

  func testAPastLaunchGetsAMenuAfterMultiviewHoldingLaunchTogether() async throws {
    let rig = try await opened()

    let items = rig.surface.transportBarCustomMenuItems
    XCTAssertEqual(items.count, 2, "expected Multiview and Watch Together")
    XCTAssertEqual((items.first as? UIAction)?.title, "Multiview")
    let menu = try XCTUnwrap(items.last as? UIMenu)
    XCTAssertEqual(menu.title, WatchTogetherButton.menuTitle)
    XCTAssertNotNil(menu.image)
    XCTAssertEqual((menu.children as? [UIAction])?.map(\.title), ["Launch Together"])
  }

  func testALiveVideoGetsNoButton() async throws {
    let live = ManifestFeed.video("now", state: "live", minutesAgo: 5, launchID: "launch-a")
    let rig = try await opened(videos: WatchTogetherRig.videos + [live], launches: nil, play: "now")
    XCTAssertNil(rig.watchTogether)
  }

  func testAPostedVideoGetsNoButton() async throws {
    let posted = ManifestFeed.video("clip", kind: "posted-video", launchID: "launch-a")
    let rig = try await opened(videos: WatchTogetherRig.videos + [posted], play: "clip")
    XCTAssertNil(rig.watchTogether)
  }

  func testAVideoWithoutALaunchGetsNoButton() async throws {
    let alone = ManifestFeed.video("alone")
    let rig = try await opened(videos: WatchTogetherRig.videos + [alone], play: "alone")
    XCTAssertNil(rig.watchTogether)
  }

  func testALaunchWithoutAFileAddressGetsNoButton() async throws {
    let launches = WatchTogetherRig.ids.map { ["id": "launch-\($0)", "title": "Launch \($0)"] }
    let rig = try await opened(launches: launches)
    XCTAssertNil(rig.watchTogether)
  }

  func testALaunchWhoseLiftoffIsNotSignedOffGetsNoButton() async throws {
    var launches = WatchTogetherRig.launches
    launches[0].removeValue(forKey: "liftoffSignedOff")
    let rig = try await opened(launches: launches)
    XCTAssertNil(rig.watchTogether)
    let beside = try await opened(launches: launches, play: "b")
    XCTAssertNotNil(beside.watchTogether, "the launch next to it lost its button")
  }

  func testABroadcastOfALaunchStillAheadGetsNoButton() async throws {
    var launches = WatchTogetherRig.launches
    launches[0]["plannedLiftoffAt"] = ManifestFeed.now.addingTimeInterval(7200).formatted(.iso8601)
    launches[0]["plannedPrecision"] = "minute"
    let rig = try await opened(launches: launches)
    XCTAssertNil(rig.watchTogether)
  }

  func testMultiviewsFullScreenGetsNoButton() async throws {
    let rig = try WatchTogetherRig(test: self)
    await rig.start()
    try rig.model.handle(.multiview(.with(rig.video("a"))))
    rig.model.openTile("a")
    try rig.attach()
    XCTAssertEqual(rig.model.screen.name, "player")
    XCTAssertTrue(rig.menus.isEmpty, "the button showed in Multiview's full screen")
    XCTAssertEqual(rig.surface.transportBarCustomMenuItems.count, 0)
  }

  func testTheSameMenuStaysOverTenTicksWithoutBeingAssignedAgain() async throws {
    let rig = try await opened()
    let first = try XCTUnwrap(rig.watchTogether)
    let assigned = rig.surface.assignments.menu

    for _ in 0 ..< 10 {
      await rig.tick()
      XCTAssertTrue(rig.watchTogether === first, "a new menu was built")
    }

    XCTAssertEqual(rig.surface.assignments.menu, assigned, "the bar's items were assigned again")
  }

  func testTheMenuComesWhenTheCatalogArrivesAfterThePlayerOpened() async throws {
    let source = try WatchTogetherRig(test: self)
    await source.start()
    let video = try source.video("a")
    let rig = try WatchTogetherRig(test: self)
    rig.fixture.fetcher.reply(.hang)
    rig.model.start()
    rig.model.open(video, options: WatchOptions(), origin: .gallery, showsStill: false)
    try rig.attach()
    XCTAssertNil(rig.watchTogether, "the button showed before the catalog was there")

    rig.fixture.answer(WatchTogetherRig.data)
    for _ in 0 ..< 5 where rig.watchTogether == nil { await rig.tick() }
    XCTAssertNotNil(rig.watchTogether, "the button did not come when the catalog arrived")
    let menu = rig.watchTogether
    await rig.tick(3)
    XCTAssertTrue(rig.watchTogether === menu)
  }

  func testPressingLaunchTogetherAsksForThePageWithThisVideo() async throws {
    let rig = try await opened(play: "b")
    let action = try XCTUnwrap(rig.watchTogether?.children.first as? UIAction)

    action.performWithSender(nil, target: nil)
    await settle()

    XCTAssertEqual(rig.model.screen.name, "launchTogether")
    XCTAssertEqual(rig.model.together?.choices.ids, ["b"])
  }
}
