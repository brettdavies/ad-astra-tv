import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MissionMultiviewTests: XCTestCase {
  private func rigOnPage(of id: String, kept: [String] = []) async throws -> TogetherPageRig {
    let rig = try TogetherPageRig(ids: ["a", "b", "c"], test: self)
    try rig.serveFiles()
    rig.model.start()
    let started = await waitUntil { rig.model.screen.name == "gallery" }
    XCTAssertTrue(started)
    if !kept.isEmpty { rig.model.keptSplit = try rig.model.chosenSession(kept.map { try video($0, in: rig) }) }
    try rig.model.openPage(of: video(id, in: rig))
    return rig
  }

  private func video(_ id: String, in rig: TogetherPageRig) throws -> Video {
    try XCTUnwrap(rig.services.catalog.state.catalog?.videos.first { $0.id == id })
  }

  func testMultiviewOpensAKeptArrangementOnlyWhenItHoldsThisVideo() async throws {
    let without = try await rigOnPage(of: "a", kept: ["b", "c"])
    without.model.press(.multiview)
    XCTAssertEqual(without.model.multiview?.tiles.map(\.id), ["a"])

    let with = try await rigOnPage(of: "c", kept: ["b", "c"])
    with.model.press(.multiview)
    XCTAssertEqual(with.model.multiview?.tiles.map(\.id), ["b", "c"])
    XCTAssertEqual(with.model.multiview?.soundID, "c")
  }

  func testBackFromMultiviewShowsThePageOnMultiview() async throws {
    let rig = try await rigOnPage(of: "a")
    rig.model.press(.multiview)
    XCTAssertEqual(rig.model.screen.name, "multiview")

    rig.model.leaveSplit()

    XCTAssertEqual(rig.model.missionPlace?.video.id, "a", "Back led to \(rig.model.screen.name)")
    XCTAssertEqual(rig.model.missionPlace?.focus, .multiview)
  }

  func testLaunchTogetherHasThisLaunchChosenAndBackReturnsWithTheKeptChoicesUnchanged() async throws {
    let rig = try await rigOnPage(of: "a")
    let read = await waitUntil { rig.services.launches.launchFile("launch-a") != nil }
    XCTAssertTrue(read, "the page did not ask for the launch file")
    rig.model.keptChoices[false] = (.launch, ["b", "c"])

    rig.model.press(JoinableMode.launchTogether)
    XCTAssertEqual(rig.model.screen.name, "launchTogether")
    XCTAssertEqual(rig.model.together?.choices.ids, ["a"])
    XCTAssertNotNil(rig.services.launches.launchFile("launch-a"), "the page's file went")

    // Another mode, chosen in a video that this page played.
    try rig.model.handle(.watch(video("b", in: rig), WatchOptions()))
    try rig.model.handle(.landTogetherWith(video("b", in: rig), .booster))
    XCTAssertEqual(rig.model.together?.mode, .land(.booster))

    rig.model.leaveTogetherPage()
    XCTAssertEqual(rig.model.missionPlace?.video.id, "a", "Back led to \(rig.model.screen.name)")
    XCTAssertEqual(rig.model.missionPlace?.focus, .multiview)
    XCTAssertEqual(rig.model.keptChoices[false]?.ids, ["b", "c"])
    XCTAssertNil(rig.model.keptChoices[true])
  }
}
