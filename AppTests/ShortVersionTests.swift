import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class ShortVersionTests: XCTestCase {
  func testARecordingWithTwoPartsOffersTheShortVersionAndOnlyThat() async throws {
    let rig = try await ShortVersionRig.make(test: self)
    XCTAssertEqual(Set(rig.chrome.infoActions.keys), [.shortVersion])
    XCTAssertNotNil(rig.chrome.overlay)
    XCTAssertFalse(rig.chrome.ownsSkips)
    XCTAssertNil(rig.chrome.subtitle)
  }

  func testLiftoffAloneOffersNothing() async throws {
    let moments = try MomentsRig.make(features: [], test: self)
    moments.playPastLaunch()
    moments.serveCatalog()
    moments.serveLaunch(MomentsData.launch(now: moments.now, liftoff: moments.liftoff))
    await moments.startCatalog()
    let feature = ShortVersion(context: PolicySpy(moments.fixture.model))
    defer { feature.close() }
    await moments.waitForFile()
    feature.handle(.tick)
    XCTAssertTrue(feature.chrome.infoActions.isEmpty)
    XCTAssertNil(feature.chrome.overlay)
  }

  func testALiveVideoWithNoDateOffersNothingUntilItHasOne() async throws {
    let rig = try await ShortVersionRig.make(live: true, dated: false, test: self)
    XCTAssertTrue(rig.chrome.infoActions.isEmpty)
    rig.player.dateOrigin = rig.moments.start.addingTimeInterval(-1990)
    await rig.waitForOffer()
    XCTAssertEqual(Set(rig.chrome.infoActions.keys), [.catchUp])
  }

  func testStartingPutsThePolicyOnNeverBeforeTheFirstJumpAndOffersOnlyStop() async throws {
    let rig = try await ShortVersionRig.make(test: self)
    await rig.press(.shortVersion)
    XCTAssertEqual(rig.spy.policies, [.never])
    XCTAssertEqual(Set(rig.chrome.infoActions.keys), [.stopShortVersion])
    XCTAssertTrue(rig.chrome.ownsSkips)
    XCTAssertEqual(rig.chrome.subtitle, "Short Version, 1 of 2")
    XCTAssertEqual(rig.player.dateTargets.count, 1)
    XCTAssertEqual(rig.spy.holds, [true, false])
  }

  func testCatchUpOnALiveVideoMakesAPartOfALostLandingTheViewerHasReached() async throws {
    let lost = MomentsData.event("Booster Landing", at: 389, kind: "land-catch", outcome: "lost")
    let rig = try await ShortVersionRig.make(live: true, events: [lost], test: self)
    await rig.press(.catchUp)
    XCTAssertEqual(rig.chrome.subtitle, "Catch Up, 1 of 2")
  }

  func testEachPartIsAnnouncedWithItsPlace() async throws {
    let rig = try await ShortVersionRig.make(events: [ShortVersionRig.separation, ShortVersionRig.landing], test: self)
    await rig.press(.shortVersion)
    await rig.skip(forward: true)
    await rig.skip(forward: true)
    XCTAssertEqual(rig.announced.words, ["Liftoff, 1 of 3.", "Stage Separation, 2 of 3.", "Booster Landing, 3 of 3."])
  }

  func testAPartIsAnnouncedBySpokenFormOfItsPlannedNameAndNeverNamesTheOutcome() async throws {
    let lost = MomentsData.event("Booster Landing", at: 389, kind: "land-catch", outcome: "lost")
    let rig = try await ShortVersionRig.make(events: [ShortVersionRig.separation, lost], test: self)
    rig.moments.serveCatalog(landingSite: "drone-ship")
    await rig.moments.fixture.services.catalog.refresh()
    rig.moments.fixture.services.preferences.spaceflightTerms = true
    rig.feature.handle(.tick)
    await rig.press(.shortVersion)
    await rig.skip(forward: true)
    await rig.skip(forward: true)
    XCTAssertEqual(rig.nameShown, "ASDS Landing")
    XCTAssertEqual(rig.announced.words, ["Liftoff, 1 of 3.", "Stage Separation, 2 of 3.", "drone ship Landing, 3 of 3."])
  }

  func testWithTheTermsOffACalledOffCatchIsStillAnnouncedUnderItsPlannedName() async throws {
    let called = MomentsData.event("Booster Catch", at: 389, kind: "land-catch", outcome: "aborted")
    let rig = try await ShortVersionRig.make(events: [called], test: self)
    await rig.press(.shortVersion)
    await rig.skip(forward: true)
    XCTAssertEqual(rig.nameShown, "Booster Catch")
    XCTAssertEqual(rig.announced.words, ["Liftoff, 1 of 2.", "Booster Catch, 2 of 2."])
  }

  func testThePartNameShowsForFiveSecondsAndTheNextPartReplacesIt() async throws {
    let rig = try await ShortVersionRig.make(test: self)
    await rig.press(.shortVersion)
    await rig.tick(4)
    XCTAssertEqual(rig.nameShown, "Liftoff")
    await rig.tick(1)
    XCTAssertNil(rig.nameShown)
    await rig.skip(forward: true)
    XCTAssertEqual(rig.nameShown, "Booster Landing")
  }

  func testTheFirstPartOfTheFirstThreeStartsCarriesTheHintUntilItsNameLeaves() async throws {
    let rig = try await ShortVersionRig.make(test: self)
    rig.moments.fixture.services.preferences.partsHints = 0
    for start in 1 ... 4 {
      rig.announced.words = []
      await rig.press(.shortVersion)
      let hint = start <= 3 ? "Press left or right to change parts." : nil
      XCTAssertEqual(rig.feature.state.hint, hint, "start \(start)")
      XCTAssertEqual(rig.announced.words, ["Liftoff, 1 of 2." + (hint.map { " \($0)" } ?? "")], "start \(start)")
      await rig.tick(5)
      XCTAssertNil(rig.feature.state.hint, "start \(start): the hint outlived the name")
      await rig.skip(forward: true)
      await rig.skip(forward: false)
      XCTAssertEqual(rig.nameShown, "Liftoff")
      XCTAssertNil(rig.feature.state.hint, "start \(start): the hint came back with the first part")
      await rig.press(.stopShortVersion)
      rig.feature.handle(.tick)
    }
  }

  func testAReelMadeOnceIsNotChangedByALandingConfirmedLaterButTheNextOneIs() async throws {
    let rig = try await ShortVersionRig.make(events: [ShortVersionRig.separation], test: self)
    await rig.press(.shortVersion)
    rig.moments.serveLaunch(MomentsData.launch(
      now: rig.moments.now, liftoff: rig.moments.liftoff, events: [ShortVersionRig.separation, ShortVersionRig.landing]
    ))
    await rig.moments.tick(12)
    rig.feature.handle(.tick)
    XCTAssertEqual(rig.chrome.subtitle, "Short Version, 1 of 2")
    await rig.press(.stopShortVersion)
    await rig.moments.tick(2)
    rig.feature.handle(.tick)
    await rig.press(.shortVersion)
    XCTAssertEqual(rig.chrome.subtitle, "Short Version, 1 of 3")
  }
}
