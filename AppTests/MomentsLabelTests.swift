import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class MomentsLabelTests: XCTestCase {
  private struct Cause {
    let name: String
    let comes: (StartOfferRig) async -> Void
    let goes: (StartOfferRig) async -> Void
  }

  private static let features = StartOfferRig.defaultFeatures + [GoLiveOffer.self, MomentsTab.self, MomentsLabel.self, ProbeFeature.self]

  private func make(
    video: Video = .flown(seconds: 3600), place: Double? = nil, shown: Int = 0, fileArrives: Bool = true
  ) async throws -> StartOfferRig {
    try await StartOfferRig.make(
      video: video, place: place, shown: shown, features: Self.features, fileArrives: fileArrives, otherIs: "ended", test: self
    )
  }

  private func isShown(_ rig: StartOfferRig) throws -> Bool {
    try XCTUnwrap(rig.model.feature(MomentsLabel.self)).state.isShown
  }

  private func count(_ rig: StartOfferRig) -> Int { rig.fixture.preferences.momentsLabels }

  func testItShowsOnceForFiveSecondsAfterTheOpeningOfferLeavesAndCountsTheLaunch() async throws {
    let rig = try await make()
    await rig.tick(8)
    XCTAssertEqual(rig.contextual.count, 2)
    XCTAssertFalse(try isShown(rig), "it stood under the offer")
    XCTAssertEqual(count(rig), 0)
    await rig.tick(2)
    XCTAssertTrue(try isShown(rig))
    XCTAssertEqual(count(rig), 1)
    await rig.tick(4)
    XCTAssertTrue(try isShown(rig))
    await rig.tick()
    XCTAssertFalse(try isShown(rig))
    await rig.tick(10)
    XCTAssertFalse(try isShown(rig), "it came back")
    XCTAssertEqual(count(rig), 1)
  }

  func testTheThirdLaunchShowsItAndTheFourthDoesNot() async throws {
    let third = try await make(shown: 2)
    await third.tick(10)
    XCTAssertTrue(try isShown(third))
    let fourth = try await make(shown: 3)
    await fourth.tick(10)
    XCTAssertFalse(try isShown(fourth))
  }

  func testWithNoOpeningOfferItWaitsForApplesFirstBarToGo() async throws {
    let rig = try await make(place: 300)
    XCTAssertFalse(try isShown(rig))
    rig.model.transportBar(visible: true)
    await rig.tick(4)
    XCTAssertFalse(try isShown(rig), "it stood under the bar")
    rig.model.transportBar(visible: false)
    await rig.tick()
    XCTAssertTrue(try isShown(rig))
  }

  func testTheBarThePanelANoticeAndACoverEachRemoveItAtOnceForGood() async throws {
    let causes = [
      Cause(name: "bar", comes: { $0.model.transportBar(visible: true) }, goes: { $0.model.transportBar(visible: false) }),
      Cause(name: "panel", comes: {
        $0.fixture.surface.isInfoPanelOpen = true
        $0.model.send(.selectPressed)
      }, goes: { $0.fixture.surface.isInfoPanelOpen = false }),
      Cause(name: "notice", comes: { await $0.publishOther("live") }, goes: { $0.model.closeOffer() }),
      Cause(name: "cover", comes: {
        ProbeFeature.offer.cover = AnyView(EmptyView())
        $0.model.refresh()
      }, goes: { _ in ProbeFeature.offer.cover = nil }),
    ]
    for cause in causes {
      let name = cause.name
      let rig = try await make(place: 300)
      await rig.tick(2)
      XCTAssertTrue(try isShown(rig), name)
      await cause.comes(rig)
      XCTAssertFalse(try isShown(rig), "it stayed with the \(name)")
      await cause.goes(rig)
      await rig.tick(3)
      XCTAssertFalse(try isShown(rig), "it came back after the \(name)")
    }
  }

  func testMomentsThatArriveMidwayBringNoLabel() async throws {
    let rig = try await make(fileArrives: false)
    await rig.tick(12)
    await rig.deliverFile()
    await rig.tick(3)
    XCTAssertTrue(rig.model.feature(MomentsTab.self)?.isOffered == true)
    XCTAssertFalse(try isShown(rig))
    XCTAssertEqual(count(rig), 0)
  }
}
