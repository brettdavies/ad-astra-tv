import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class StartOfferLiveTests: XCTestCase {
  private static let live = Video.flown(live: true)
  private static let two = ["Watch from Start", "Keep Watching"]
  private static let three = ["Watch from Start", "Catch Up", "Keep Watching"]

  func testLiveWithPartsToCatchUpOnOffersWatchFromStartCatchUpAndKeepWatching() async throws {
    let rig = try await StartOfferRig.make(video: Self.live, test: self)
    await rig.tick()
    XCTAssertEqual(rig.contextual, Self.three)
  }

  func testLiveBeforeThatOffersTheTwoAsBefore() async throws {
    let rig = try await StartOfferRig.make(video: Self.live, events: [], test: self)
    await rig.tick(3)
    XCTAssertEqual(rig.contextual, Self.two)
  }

  func testCatchUpIsAddedWhenTheReelIsFoundOnTheFirstTickAfterTheOfferShows() async throws {
    let rig = try await StartOfferRig.make(video: Self.live, dated: false, test: self)
    await rig.playing()
    XCTAssertEqual(rig.contextual, Self.two)
    rig.player.dateOrigin = rig.moments.start.addingTimeInterval(-1990)
    await rig.tick()
    XCTAssertEqual(rig.contextual, Self.three)
  }

  func testCatchUpIsNotAddedAfterThatTickAndStaysInThePanel() async throws {
    let rig = try await StartOfferRig.make(video: Self.live, dated: false, test: self)
    await rig.playing()
    await rig.tick()
    rig.player.dateOrigin = rig.moments.start.addingTimeInterval(-1990)
    await rig.tick(2)
    XCTAssertEqual(rig.contextual, Self.two)
    XCTAssertTrue(rig.fixture.surface.infoViewActions?.map(\.title).contains("Catch Up") == true)
  }

  func testCatchUpStartsTheReelAndTheOfferGoes() async throws {
    let rig = try await StartOfferRig.make(video: Self.live, test: self)
    await rig.tick()
    try await rig.press("Catch Up")
    await rig.tick()
    XCTAssertEqual(rig.contextual, [])
    XCTAssertEqual(rig.model.metadata.subtitle, "Catch Up, 1 of 2")
  }

  func testKeepWatchingAndBackStartNoReelAndTheOfferNeverComesBack() async throws {
    let kept = try await StartOfferRig.make(video: Self.live, test: self)
    await kept.tick()
    try await kept.press("Keep Watching")
    await kept.tick(3)
    XCTAssertEqual(kept.contextual, [])
    XCTAssertNil(kept.model.metadata.subtitle)

    let backed = try await StartOfferRig.make(video: Self.live, test: self)
    await backed.tick()
    backed.model.backPressed()
    await backed.tick(3)
    XCTAssertEqual(backed.contextual, [])
    XCTAssertEqual(backed.requests.count, 0)
  }

  func testAnotherBroadcastGoingLiveTakesTheCatchUpOfferDown() async throws {
    let rig = try await StartOfferRig.make(
      video: Self.live, features: StartOfferRig.defaultFeatures + [GoLiveOffer.self], otherIs: "ended", test: self
    )
    await rig.tick()
    XCTAssertEqual(rig.contextual, Self.three)
    await rig.publishOther("live")
    XCTAssertEqual(rig.contextual, ["Watch Live", "Keep Watching"])
  }

  func testCatchUpStartedFromThePanelTakesTheOfferDown() async throws {
    let rig = try await StartOfferRig.make(video: Self.live, test: self)
    await rig.tick()
    XCTAssertEqual(rig.contextual, Self.three)
    try await rig.choose("Catch Up")
    await rig.tick()
    XCTAssertEqual(rig.contextual, [])
  }

  func testTheLaunchFileIsAskedForOnceForALiveVideoToo() async throws {
    let rig = try await StartOfferRig.make(video: Self.live, test: self)
    await rig.tick(3)
    XCTAssertEqual(rig.launchRequests, 1)
  }
}
