import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class ShortVersionMomentTests: XCTestCase {
  private func openReel() async throws -> MomentsRig {
    let rig = try MomentsRig.make(features: [MomentsTab.self, ShortVersion.self], test: self)
    let tab = try await rig.openTab(events: [ShortVersionRig.landing])
    XCTAssertNotNil(tab)
    rig.places.save(100, for: "sample-1")
    await rig.tick(12)
    return rig
  }

  func testAMomentChosenDuringTheReelEndsItAndKeepsTheOldPlaceForFiveMinutes() async throws {
    let rig = try await openReel()
    try trigger(XCTUnwrap(rig.fixture.surface.infoViewActions.first { $0.title == "Short Version" }))
    await rig.tick(3)
    XCTAssertEqual(rig.fixture.model.metadata.subtitle, "Short Version, 1 of 2")
    try XCTUnwrap(rig.tab).select("start")
    await rig.tick(2)
    XCTAssertNil(rig.fixture.model.metadata.subtitle)
    XCTAssertEqual(rig.fixture.player.position, 2, accuracy: 3, "the reel pulled the video away from the Moment")
    for _ in 0 ..< 24 {
      rig.fixture.player.advance(by: 10)
      await rig.tick(10)
    }
    rig.fixture.model.close()
    XCTAssertEqual(rig.places.place(for: "sample-1"), 100, "leaving at four minutes moved the saved place")
  }

  func testStoppingTheReelHandsBackTheOrdinarySaveRuleAfterTenSeconds() async throws {
    let rig = try await openReel()
    try trigger(XCTUnwrap(rig.fixture.surface.infoViewActions.first { $0.title == "Short Version" }))
    await rig.tick(3)
    try trigger(XCTUnwrap(rig.fixture.surface.infoViewActions.first { $0.title == "Stop Short Version" }))
    await rig.tick(12)
    rig.fixture.model.close()
    XCTAssertNotEqual(rig.places.place(for: "sample-1"), 100)
  }
}
