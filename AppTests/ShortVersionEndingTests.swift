import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class ShortVersionEndingTests: XCTestCase {
  func testStopLeavesTheVideoPlayingWhereItIsAndRestoresTheSavePolicy() async throws {
    let rig = try await ShortVersionRig.make(test: self)
    await rig.press(.shortVersion)
    await rig.tick(10)
    let place = rig.player.position
    await rig.press(.stopShortVersion)
    XCTAssertEqual(rig.spy.policies, [.never, .save])
    XCTAssertEqual(rig.player.position, place)
    XCTAssertEqual(rig.player.state, .playing)
    XCTAssertEqual(Set(rig.chrome.infoActions.keys), [.shortVersion])
    XCTAssertFalse(rig.chrome.ownsSkips)
    XCTAssertNil(rig.chrome.subtitle)
    XCTAssertNil(rig.nameShown)
    XCTAssertFalse(rig.feature.state.isBlack)
    XCTAssertEqual(rig.spy.holds, [true, false])
    XCTAssertTrue(rig.requests.requests.isEmpty)
  }

  func testAScrubEndsItAndRestoresTheSavePolicy() async throws {
    let rig = try await ShortVersionRig.make(test: self)
    await rig.press(.shortVersion)
    rig.feature.handle(.userMoved(to: 5000))
    XCTAssertEqual(rig.spy.policies, [.never, .save])
    XCTAssertNil(rig.chrome.subtitle)
  }

  func testAnotherPartMovingTheVideoEndsItWithTheMomentsRuleAndNeverTheSaveRule() async throws {
    let rig = try await ShortVersionRig.make(test: self)
    await rig.press(.shortVersion)
    await rig.tick(3)
    _ = await rig.player.seek(to: 20000, tolerance: 0)
    await rig.tick()
    XCTAssertEqual(rig.spy.policies, [.never, .after(seconds: 300)])
    XCTAssertEqual(rig.player.position, 20001, accuracy: 0.001)
    XCTAssertEqual(rig.player.dateTargets.count, 1, "the reel moved the video again")
  }

  func testARecordingThatFinishesLeavesThePlayerAndKeepsTheSavedPlace() async throws {
    let rig = try await ShortVersionRig.make(test: self)
    rig.places.save(100, for: "sample-1")
    await rig.press(.shortVersion)
    await rig.tick(46)
    XCTAssertEqual(rig.chrome.subtitle, "Short Version, 2 of 2")
    XCTAssertTrue(rig.requests.requests.isEmpty)
    await rig.tick(46)
    XCTAssertEqual(rig.requests.leaves, 1)
    guard case let .leavePlayer(alert)? = rig.requests.requests.last else { return XCTFail("the player was not left") }
    XCTAssertNil(alert)
    XCTAssertEqual(rig.spy.policies, [.never], "the policy was changed on the way out")
    rig.moments.fixture.model.close()
    XCTAssertEqual(rig.places.place(for: "sample-1"), 100)
    XCTAssertEqual(rig.spy.holds, [true, false, true, false, true, false], "one hold per move: start, second part, the end")
  }

  func testCatchUpEndsAtTheLiveEdgeSetsTheSavePolicyAndSaysSo() async throws {
    let rig = try await ShortVersionRig.make(live: true, test: self)
    await rig.press(.catchUp)
    await rig.skip(forward: true)
    XCTAssertEqual(rig.chrome.subtitle, "Catch Up, 2 of 2")
    for _ in 0 ..< 20 {
      rig.player.advance(by: 1)
      rig.feature.handle(.tick)
    }
    await rig.skip(forward: true)
    XCTAssertEqual(rig.player.position, rig.player.seekableRange?.upperBound ?? -1, accuracy: 3)
    XCTAssertEqual(rig.spy.policies, [.never, .save])
    XCTAssertEqual(rig.announced.words.last, "Sample Flight, live.")
    XCTAssertEqual(rig.requests.leaves, 0)
    XCTAssertNil(rig.chrome.subtitle)
  }

  func testWhenEveryJumpFailsTheReelEndsInPlaceWithoutLeaving() async throws {
    let rig = try await ShortVersionRig.make(test: self)
    rig.player.seeksSucceed = false
    await rig.press(.shortVersion)
    XCTAssertEqual(rig.spy.policies, [.never, .save])
    XCTAssertEqual(rig.requests.leaves, 0)
    XCTAssertEqual(rig.player.position, 100)
    XCTAssertEqual(Set(rig.chrome.infoActions.keys), [.shortVersion])
    XCTAssertTrue(rig.announced.words.isEmpty)
    XCTAssertFalse(rig.feature.state.isBlack)
  }

  func testClosingDuringTheFadeOutChangesNoPolicyAndClearsTheCover() async throws {
    let rig = try await ShortVersionRig.make(test: self)
    rig.chrome.infoActions[.shortVersion]?()
    await rig.waitForFade()
    XCTAssertTrue(rig.feature.state.isBlack)
    rig.feature.close()
    XCTAssertEqual(rig.spy.policies, [.never])
    XCTAssertFalse(rig.feature.state.isBlack)
    XCTAssertTrue(rig.spy.holds.isEmpty)
    XCTAssertTrue(rig.player.dateTargets.isEmpty)
  }

  func testClosingWhileTheJumpIsInFlightReleasesTheHoldAndTheCover() async throws {
    let rig = try await ShortVersionRig.make(test: self)
    let gated = rig.moments.install(GatedPlayer())
    rig.chrome.infoActions[.shortVersion]?()
    await rig.waitForFade()
    await rig.time.advance(by: 0.31)
    _ = await waitUntil { gated.isHolding }
    XCTAssertEqual(rig.spy.holds, [true])
    XCTAssertTrue(rig.feature.state.isBlack)
    rig.feature.close()
    XCTAssertEqual(rig.spy.holds, [true, false])
    XCTAssertFalse(rig.feature.state.isBlack)
    XCTAssertEqual(rig.spy.policies, [.never])
    gated.release()
    await settle()
    XCTAssertEqual(gated.seeks, 1)
  }

  func testTheFadeBlacksOutBeforeTheJumpAndClearsAfterIt() async throws {
    let rig = try await ShortVersionRig.make(test: self)
    rig.chrome.infoActions[.shortVersion]?()
    await rig.waitForFade()
    XCTAssertTrue(rig.feature.state.isBlack)
    XCTAssertTrue(rig.player.dateTargets.isEmpty)
    await rig.finishFades()
    XCTAssertFalse(rig.feature.state.isBlack)
    XCTAssertEqual(rig.player.dateTargets.count, 1)
  }

  func testAReplacedPlayerIsUsedForTheNextJump() async throws {
    let rig = try await ShortVersionRig.make(test: self)
    await rig.press(.shortVersion)
    let replacement = FakePlayer()
    replacement.dateOrigin = rig.player.dateOrigin
    replacement.duration = 86400
    replacement.position = 2806
    replacement.play()
    rig.spy.swapPlayer(to: replacement)
    await rig.skip(forward: true)
    XCTAssertEqual(replacement.dateTargets.count, 1)
    XCTAssertEqual(rig.player.dateTargets.count, 1)
  }

  func testClosingReleasesTheLaunchFileOnce() async throws {
    let rig = try await ShortVersionRig.make(test: self)
    XCTAssertNotNil(rig.moments.fixture.services.launches.launchFile(MomentsData.launchID))
    rig.feature.close()
    rig.feature.close()
    XCTAssertNil(rig.moments.fixture.services.launches.launchFile(MomentsData.launchID))
  }
}
