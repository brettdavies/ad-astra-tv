import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import UIKit
import XCTest

@MainActor
final class MultiviewButtonTests: XCTestCase {
  private func opened(
    videos: [[String: Any]]? = nil, launches: [[String: Any]]? = nil, play id: String = "a"
  ) async throws -> WatchTogetherRig {
    let rig = try WatchTogetherRig(videos: videos, launches: launches, test: self)
    await rig.start()
    try await rig.watch(id)
    return rig
  }

  private func landings(_ ids: [String]) -> [[String: Any]] {
    WatchTogetherRig.launches.map { entry in
      var made = entry
      if ids.contains((entry["id"] as? String)?.replacingOccurrences(of: "launch-", with: "") ?? "") {
        made["landings"] = ["Booster Catch"]
      }
      return made
    }
  }

  private func titles(_ rig: WatchTogetherRig) -> [String]? {
    (rig.multiviewMenu?.children as? [UIAction])?.map(\.title)
  }

  private func assertOnlyTheButton(_ rig: WatchTogetherRig, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertNil(rig.multiviewMenu, "a menu showed", file: file, line: line)
    XCTAssertEqual(rig.barItems.count, 1, file: file, line: line)
    let action = rig.barItems.first as? UIAction
    XCTAssertEqual(action?.title, "Multiview", file: file, line: line)
    XCTAssertNotNil(action?.image, file: file, line: line)
  }

  func testAPastLaunchWithBothModesGetsOneMenuOfThree() async throws {
    let rig = try await opened(launches: landings(["a"]))

    XCTAssertEqual(rig.barItems.count, 1, "expected one element for Multiview")
    let menu = try XCTUnwrap(rig.multiviewMenu)
    XCTAssertEqual(menu.title, "Multiview")
    XCTAssertNotNil(menu.image)
    XCTAssertEqual(titles(rig), ["Add a Video", "Launch Together", "Land Together"])
  }

  func testAPastLaunchWithOneModeGetsAMenuOfTwo() async throws {
    let rig = try await opened()
    XCTAssertEqual(rig.barItems.count, 1)
    XCTAssertEqual(titles(rig), ["Add a Video", "Launch Together"])
  }

  func testALiveVideoGetsTheButtonAndNoMenu() async throws {
    let live = ManifestFeed.video("now", state: "live", minutesAgo: 5, launchID: "launch-a")
    let rig = try await opened(videos: WatchTogetherRig.videos + [live], launches: nil, play: "now")
    assertOnlyTheButton(rig)
  }

  func testAPostedVideoGetsTheButtonAndNoMenu() async throws {
    let posted = ManifestFeed.video("clip", kind: "posted-video", launchID: "launch-a")
    let rig = try await opened(videos: WatchTogetherRig.videos + [posted], play: "clip")
    assertOnlyTheButton(rig)
  }

  func testAVideoWithoutALaunchGetsTheButtonAndNoMenu() async throws {
    let alone = ManifestFeed.video("alone")
    let rig = try await opened(videos: WatchTogetherRig.videos + [alone], play: "alone")
    assertOnlyTheButton(rig)
  }

  func testALaunchWithoutAFileAddressGetsTheButtonAndNoMenu() async throws {
    let launches = WatchTogetherRig.ids.map { ["id": "launch-\($0)", "title": "Launch \($0)"] }
    try await assertOnlyTheButton(opened(launches: launches))
  }

  func testALaunchWhoseLiftoffIsNotSignedOffGetsTheButtonAndTheLaunchBesideItAMenu() async throws {
    var launches = WatchTogetherRig.launches
    launches[0].removeValue(forKey: "liftoffSignedOff")
    try await assertOnlyTheButton(opened(launches: launches))
    let beside = try await opened(launches: launches, play: "b")
    XCTAssertNotNil(beside.multiviewMenu, "the launch next to it lost its menu")
  }

  func testABroadcastOfALaunchStillAheadGetsTheButtonAndNoMenu() async throws {
    var launches = WatchTogetherRig.launches
    launches[0]["plannedLiftoffAt"] = ManifestFeed.now.addingTimeInterval(7200).formatted(.iso8601)
    launches[0]["plannedPrecision"] = "minute"
    try await assertOnlyTheButton(opened(launches: launches))
  }

  func testMultiviewsFullScreenGetsNoButton() async throws {
    let rig = try WatchTogetherRig(test: self)
    await rig.start()
    try rig.model.handle(.multiview(.with(rig.video("a"))))
    rig.model.openTile("a")
    try rig.attach()
    XCTAssertEqual(rig.model.screen.name, "player")
    XCTAssertTrue(rig.barItems.isEmpty, "the button showed in Multiview's full screen")
  }

  func testTheSameMenuStaysOverTenReadsWithoutBeingAssignedAgain() async throws {
    let rig = try await opened()
    let first = try XCTUnwrap(rig.multiviewMenu)
    let assigned = rig.surface.assignments.menu

    for _ in 0 ..< 10 {
      await rig.tick()
      XCTAssertTrue(rig.multiviewMenu === first, "a new menu was built")
    }

    XCTAssertEqual(rig.surface.assignments.menu, assigned, "the bar's items were assigned again")
  }

  func testTheSameButtonStaysOverTenReadsWithoutBeingAssignedAgain() async throws {
    let posted = ManifestFeed.video("clip", kind: "posted-video", launchID: "launch-a")
    let rig = try await opened(videos: WatchTogetherRig.videos + [posted], play: "clip")
    let first = try XCTUnwrap(rig.barItems.first)
    let assigned = rig.surface.assignments.menu

    for _ in 0 ..< 10 {
      await rig.tick()
      XCTAssertTrue(rig.barItems.first === first, "a new button was built")
    }

    XCTAssertEqual(rig.surface.assignments.menu, assigned, "the bar's items were assigned again")
  }

  func testTheButtonBecomesTheMenuWhenTheCatalogArrivesAfterThePlayerOpened() async throws {
    let source = try WatchTogetherRig(test: self)
    await source.start()
    let video = try source.video("a")
    let rig = try WatchTogetherRig(test: self)
    rig.fixture.fetcher.reply(.hang)
    rig.model.start()
    rig.model.open(video, options: WatchOptions(), origin: .gallery, showsStill: false)
    try rig.attach()
    XCTAssertNil(rig.multiviewMenu, "the menu showed before the catalog was there")
    XCTAssertEqual(rig.barItems.count, 1, "the button was missing before the catalog was there")

    rig.fixture.answer(WatchTogetherRig.data)
    for _ in 0 ..< 5 where rig.multiviewMenu == nil { await rig.tick() }
    XCTAssertNotNil(rig.multiviewMenu, "the menu did not come when the catalog arrived")
    let menu = rig.multiviewMenu
    await rig.tick(3)
    XCTAssertTrue(rig.multiviewMenu === menu)
  }

  func testAddAVideoOpensMultiviewWithThisVideo() async throws {
    let rig = try await opened(play: "b")
    let add = try XCTUnwrap(rig.action("Add a Video"))

    add.performWithSender(nil, target: nil)
    await settle()

    XCTAssertEqual(rig.model.screen.name, "multiview")
    XCTAssertEqual(rig.model.multiview?.tiles.map(\.id), ["b"])
  }

  func testTheButtonOnALiveVideoOpensBothLiveBroadcastsSideBySideWithThisOneFirst() async throws {
    let first = ManifestFeed.live("live-1", minutesAgo: 30)
    let second = ManifestFeed.live("live-2", minutesAgo: 10)
    let rig = try await opened(videos: WatchTogetherRig.videos + [first], play: "live-1")
    rig.fixture.serve(ManifestFeed.data(WatchTogetherRig.videos + [first, second], launches: WatchTogetherRig.launches))
    await rig.model.services.catalog.refresh()
    await rig.tick()
    let button = try XCTUnwrap(rig.barItems.first as? UIAction)

    button.performWithSender(nil, target: nil)
    await settle()

    XCTAssertEqual(rig.model.screen.name, "multiview")
    XCTAssertEqual(rig.model.multiview?.tiles.map(\.id), ["live-1", "live-2"])
  }

  func testLaunchTogetherAsksForThePageWithThisVideo() async throws {
    let rig = try await opened(play: "b")
    let action = try XCTUnwrap(rig.action("Launch Together"))

    action.performWithSender(nil, target: nil)
    await settle()

    XCTAssertEqual(rig.model.screen.name, "launchTogether")
    XCTAssertEqual(rig.model.together?.choices.ids, ["b"])
  }
}
