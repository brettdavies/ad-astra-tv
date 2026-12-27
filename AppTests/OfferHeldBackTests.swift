import AdAstraCore
@testable import AdAstraTV
import XCTest

@MainActor
final class OfferHeldBackTests: XCTestCase {
  func testTheBackThatHidesTheBarBringsInNoOpeningOffer() async throws {
    for video in [Video.flown(seconds: 3600), .flown(live: true)] {
      let rig = try await StartOfferRig.make(video: video, test: self)
      rig.model.transportBar(visible: true)
      await rig.tick()
      rig.model.backSeen()
      rig.model.transportBar(visible: false)
      await rig.tick(2)
      XCTAssertEqual(rig.contextual, [], "live \(video.isLive)")
    }
  }

  func testABackThatClosesAMenuInTheBarLeavesTheOfferForWhenTheBarGoes() async throws {
    let rig = try await StartOfferRig.make(test: self)
    rig.model.transportBar(visible: true)
    await rig.tick()
    rig.fixture.surface.isInfoPanelOpen = true
    rig.model.backSeen()
    rig.fixture.surface.isInfoPanelOpen = false
    rig.model.transportBar(visible: false)
    XCTAssertEqual(rig.contextual.count, 2)
  }

  func testChoosingAMomentEndsTheOpeningOffer() async throws {
    for video in [Video.flown(seconds: 3600), .flown(live: true)] {
      let rig = try await StartOfferRig.make(
        video: video, features: StartOfferRig.defaultFeatures + [MomentsTab.self], test: self
      )
      rig.model.transportBar(visible: true)
      await rig.tick()
      rig.fixture.surface.isInfoPanelOpen = true
      rig.model.transportBar(visible: false)
      try XCTUnwrap(rig.moments.tab).select("liftoff")
      rig.fixture.surface.isInfoPanelOpen = false
      await rig.tick(2)
      XCTAssertEqual(rig.contextual, [], "live \(video.isLive)")
    }
  }

  func testAnOpenPanelHoldsTheOfferAndItsTitleBackUntilItCloses() async throws {
    let rig = try await StartOfferRig.make(test: self)
    rig.fixture.surface.isInfoPanelOpen = true
    await rig.tick()
    XCTAssertEqual(rig.contextual, [])
    rig.fixture.surface.isInfoPanelOpen = false
    await rig.tick()
    XCTAssertEqual(rig.contextual.count, 2)
  }
}
