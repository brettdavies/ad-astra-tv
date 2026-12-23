import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MomentsPlaceTests: XCTestCase {
  private func startHeldJump(_ rig: MomentsRig) async throws -> GatedPlayer {
    let tab = try await rig.openTab()
    await rig.tick(9)
    XCTAssertEqual(rig.places.place(for: "sample-1"), 100, "the first save did not fall due")
    let gated = rig.install(GatedPlayer())
    tab.select("liftoff")
    let held = await waitUntil { gated.isHolding }
    XCTAssertTrue(held)
    return gated
  }

  func testAPeriodicSaveFallingInsideAJumpMustNotMoveTheSavedPlace() async throws {
    let rig = try MomentsRig.make(test: self)
    let gated = try await startHeldJump(rig)
    await rig.tick(10)
    gated.release()
    await settle()
    XCTAssertEqual(rig.places.place(for: "sample-1"), 100, "a periodic save stored the jump target")
  }

  func testLeavingInsideAJumpMustNotSaveTheTarget() async throws {
    let rig = try MomentsRig.make(test: self)
    let gated = try await startHeldJump(rig)
    rig.fixture.model.close()
    gated.release()
    await settle()
    XCTAssertEqual(rig.places.place(for: "sample-1"), 100, "leaving stored the jump target")
  }

  func testEachFeatureGivesBackItsOwnRequestExactlyOnceAtClose() async throws {
    let rig = try MomentsRig.make(video: .flown(live: true), features: [MomentsTab.self, HeadsUpOverlay.self], test: self)
    rig.fixture.player.seekableRange = 0 ... 1000
    rig.fixture.player.position = 1000
    rig.fixture.player.dateOrigin = rig.start.addingTimeInterval(-1000)
    rig.serveCatalog()
    rig.serveLaunch(MomentsData.launch(now: rig.now, liftoff: rig.liftoff))
    await rig.startCatalog()
    let launches = rig.fixture.services.launches
    launches.request(launch: MomentsData.launchID, at: MomentsData.address)
    rig.fixture.startAndAttach()
    await rig.tick()
    await rig.waitForFile()

    rig.fixture.model.close()
    rig.fixture.model.close()
    XCTAssertNotNil(launches.launchFile(MomentsData.launchID), "a feature gave back more than it asked for")
    launches.release(launch: MomentsData.launchID)
    XCTAssertNil(launches.launchFile(MomentsData.launchID))
  }

  func testTheFeaturesHoldTheFileWhileOpenAndGiveItBackAtClose() async throws {
    let rig = try MomentsRig.make(video: .flown(live: true), features: [MomentsTab.self, HeadsUpOverlay.self], test: self)
    rig.fixture.player.seekableRange = 0 ... 1000
    rig.fixture.player.dateOrigin = rig.start.addingTimeInterval(-1000)
    rig.serveCatalog()
    rig.serveLaunch(MomentsData.launch(now: rig.now, liftoff: rig.liftoff))
    await rig.startCatalog()
    let launches = rig.fixture.services.launches
    launches.request(launch: MomentsData.launchID, at: MomentsData.address)
    rig.startAndAttach(at: 1000)
    await rig.tick()
    await rig.waitForFile()

    launches.release(launch: MomentsData.launchID)
    XCTAssertNotNil(launches.launchFile(MomentsData.launchID), "the features did not ask for the file")
    rig.fixture.model.close()
    XCTAssertNil(launches.launchFile(MomentsData.launchID), "a feature kept its request after close")
  }
}
