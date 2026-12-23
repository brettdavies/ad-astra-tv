import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MomentsPlaceTests: XCTestCase {
  func testASaveFallingInsideAJumpMustNotMoveTheSavedPlace() async throws {
    let rig = try MomentsRig.make(test: self)
    let tab = try await rig.openTab()
    await rig.tick(7)
    XCTAssertNil(rig.places.place(for: "sample-1"))
    let gated = rig.install(GatedPlayer())
    gated.inner.position = 100
    gated.inner.play()

    tab.select("liftoff")
    let held = await waitUntil { gated.isHolding }
    XCTAssertTrue(held)
    await rig.tick()
    gated.release()
    await settle()
    XCTAssertNil(rig.places.place(for: "sample-1"), "the position was saved while the jump was still landing")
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
}
