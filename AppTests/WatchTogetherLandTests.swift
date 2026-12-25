import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import UIKit
import XCTest

@MainActor
final class WatchTogetherLandTests: XCTestCase {
  private typealias Landings = [String: [String]]
  private typealias Rig = WatchTogetherRig

  private func launches(_ landings: Landings, unsigned: Set<String> = []) -> [[String: Any]] {
    WatchTogetherRig.launches.map { entry in
      var made = entry
      let id = (entry["id"] as? String)?.replacingOccurrences(of: "launch-", with: "") ?? ""
      if let titles = landings[id] { made["landings"] = titles }
      if unsigned.contains(id) { made.removeValue(forKey: "liftoffSignedOff") }
      return made
    }
  }

  private func opened(_ landings: Landings, unsigned: Set<String> = [], play id: String = "a") async throws -> Rig {
    let rig = try WatchTogetherRig(launches: launches(landings, unsigned: unsigned), test: self)
    await rig.start()
    try await rig.watch(id)
    return rig
  }

  private func titles(_ rig: WatchTogetherRig) -> [String]? {
    (rig.multiviewMenu?.children as? [UIAction])?.map(\.title)
  }

  private func openPage(_ rig: WatchTogetherRig, item title: String) async throws {
    let action = try XCTUnwrap(rig.action(title))
    action.performWithSender(nil, target: nil)
    let shown = await waitUntil { rig.model.screen.name == "launchTogether" }
    XCTAssertTrue(shown, "the page did not open; screen \(rig.model.screen.name)")
  }

  func testALaunchWithALandingGetsBothModesAndBothIconsLoad() async throws {
    let rig = try await opened(["a": ["Booster Catch"]])

    XCTAssertEqual(titles(rig), ["Add a Video", "Launch Together", "Land Together"])
    let actions = try XCTUnwrap(rig.multiviewMenu?.children as? [UIAction])
    XCTAssertTrue(actions.allSatisfy { $0.image != nil }, "an icon did not load")
    XCTAssertNotNil(rig.multiviewMenu?.image)
  }

  func testALaunchWithNoLandingGetsLaunchTogetherBesideAddAVideo() async throws {
    let rig = try await opened([:])
    XCTAssertEqual(titles(rig), ["Add a Video", "Launch Together"])
  }

  func testALaunchThatCannotTakePartInEitherModeGetsTheButtonAloneWhateverItLands() async throws {
    let rig = try await opened(["a": ["Booster Catch"]], unsigned: ["a"])
    XCTAssertNil(rig.multiviewMenu)
    XCTAssertEqual(rig.barItems.map(\.title), ["Multiview"])
  }

  func testLandTogetherOpensTheBoosterPageWithThisLaunchChosen() async throws {
    let rig = try await opened(["a": ["Booster Catch", "Ship Catch"]], play: "a")

    try await openPage(rig, item: "Land Together")

    XCTAssertEqual(rig.model.together?.mode, .land(.booster))
    XCTAssertEqual(rig.model.together?.choices.ids, ["a"])
    XCTAssertEqual(rig.model.togetherPlan?.chosen.map(\.id), ["a"])
  }

  func testWhereOnlyTheShipsLandingCountsItOpensShips() async throws {
    let rig = try await opened(["a": ["Ship Splashdown"], "b": ["Booster Landing"]], play: "a")
    XCTAssertEqual(titles(rig), ["Add a Video", "Launch Together", "Land Together"])

    try await openPage(rig, item: "Land Together")

    XCTAssertEqual(rig.model.together?.mode, .land(.ship))
    XCTAssertEqual(rig.model.together?.choices.ids, ["a"])
  }

  func testTheLaunchTogetherItemStillOpensLaunchTogether() async throws {
    let rig = try await opened(["a": ["Booster Catch"]])

    try await openPage(rig, item: "Launch Together")

    XCTAssertEqual(rig.model.together?.mode, .launch)
    XCTAssertEqual(rig.model.together?.choices.ids, ["a"])
  }

  func testBackFromAPageOpenedHereReturnsToTheVideo() async throws {
    let rig = try await opened(["a": ["Booster Catch"]])
    try await openPage(rig, item: "Land Together")

    rig.model.leaveTogetherPage()

    guard case let .player(player, _) = rig.model.screen else { return XCTFail("not on a player: \(rig.model.screen.name)") }
    XCTAssertEqual(player.video.id, "a")
    XCTAssertNil(rig.model.together)
  }
}
