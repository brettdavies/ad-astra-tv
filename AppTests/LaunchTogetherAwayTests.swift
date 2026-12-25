import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class LaunchTogetherAwayTests: XCTestCase {
  private func started(_ shown: [Flight] = [Flights.a, Flights.b]) async throws -> TogetherRig {
    let rig = try await TogetherRig.make(showing: shown, test: self)
    await rig.turnOn()
    await rig.play(60)
    return rig
  }

  func testAPictureThatIsReconnectingIsNotTheLeaderEvenWhenItHasTheSound() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    rig.model.moved(to: "b")
    XCTAssertEqual(rig.model.soundID, "b")
    rig.fake("b").seeksSucceed = false
    await rig.turnOn()
    await rig.reach(.reconnecting, of: "b")
    XCTAssertEqual(rig.tile("b").phase, .reconnecting)
    await rig.play(10)
    let jumps = rig.fake("a").dateTargets.count
    let place = rig.fake("a").position
    rig.model.togglePlayPause()
    rig.model.togglePlayPause()
    await settle()
    XCTAssertEqual(rig.fake("a").dateTargets.count, jumps, "it was moved to follow the picture that is reconnecting")
    XCTAssertEqual(rig.startsCount("a"), 2)
    XCTAssertEqual(rig.lastStart("a")?.seconds ?? 0, place, accuracy: 1e-6)
  }

  func testAPictureThatCannotPlayIsLeftOutOfTheSharedStart() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], failing: ["b"], test: self)
    XCTAssertEqual(rig.tile("b").phase, .cannotPlay)
    await rig.turnOn()
    XCTAssertEqual(rig.startsCount("a"), 1, "it waited for the picture that cannot play")
    XCTAssertEqual(rig.startsCount("b"), 0)
    XCTAssertEqual(rig.lastStart("a")?.seconds, rig.place("a", atClock: -30))
  }

  func testTurningItOffWhilePictureIsReconnectingLeavesItPlayingWhenItComesBack() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    rig.fake("b").prerollHangs = true
    await rig.turnOn()
    await rig.rig.tick(11)
    XCTAssertEqual(rig.tile("b").phase, .reconnecting)
    await rig.perform(.launchTogether)
    XCTAssertFalse(rig.together.isOn)
    let candidate = await rig.rig.candidate(3)
    candidate.dateOrigin = Flights.b.origin
    candidate.duration = Double(Flights.b.duration)
    candidate.send(.ready)
    let swapped = await waitUntil { rig.tile("b").player === candidate }
    XCTAssertTrue(swapped, "the new player was never used")
    XCTAssertTrue(candidate.wantsToPlay)
  }

  func testTurningItOffWhilePictureIsReconnectingLeavesTheNewTryToTheNewPlayer() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    let old = rig.fake("b")
    old.prerollHangs = true
    await rig.turnOn()
    await rig.rig.tick(11)
    await rig.reach(.reconnecting, of: "b")
    await rig.perform(.launchTogether)
    XCTAssertFalse(rig.together.isOn)
    old.send(.state(.playing))
    old.send(.firstFrame)
    await settle()
    XCTAssertEqual(rig.tile("b").phase, .reconnecting)
    let candidate = await rig.rig.candidate(3)
    XCTAssertFalse(candidate.isClosed, "the new try was cancelled by the old player")
    candidate.dateOrigin = Flights.b.origin
    candidate.duration = Double(Flights.b.duration)
    candidate.send(.ready)
    let swapped = await waitUntil { rig.tile("b").player === candidate }
    XCTAssertTrue(swapped, "the new player was never used")
    candidate.send(.firstFrame)
    await settle()
    XCTAssertEqual(rig.tile("b").phase, .playing)
  }

  func testAVideoThatEndsInFullScreenDoesNotPauseTheOthersWhenItComesBack() async throws {
    let rig = try await started()
    _ = try XCTUnwrap(rig.model.enterFullScreen("b"))
    rig.fake("b").pause()
    rig.fake("b").send(.ended)
    await settle()
    rig.model.exitFullScreen()
    await settle()
    XCTAssertEqual(rig.tile("b").phase, .ended)
    XCTAssertTrue(rig.fake("a").wantsToPlay)
    XCTAssertTrue(rig.together.viewerWantsPlay)
  }

  func testGoingToFullScreenDuringAStallHoldReleasesTheHoldAndTheOthersGoOn() async throws {
    let rig = try await started([Flights.a, Flights.b, Flights.c])
    rig.fake("b").prerollHangs = true
    await rig.stall("b")
    XCTAssertEqual(rig.together.holding, "b")
    XCTAssertFalse(rig.fake("c").wantsToPlay)
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    await settle()
    XCTAssertNil(rig.together.holding)
    XCTAssertTrue(rig.fake("a").wantsToPlay)
    XCTAssertTrue(rig.fake("b").wantsToPlay)
    XCTAssertTrue(rig.fake("c").wantsToPlay)
    XCTAssertEqual(rig.lastStart("b")?.hostTime, rig.lastStart("c")?.hostTime)
  }

  func testGoingToTheBackgroundDuringTheStartDropsItAndComingBackStartsThePicturesTogether() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    rig.fake("b").prerollHangs = true
    await rig.turnOn()
    XCTAssertNotNil(rig.together.run)
    rig.model.scenePhaseChanged(.background)
    XCTAssertNil(rig.together.run)
    rig.model.resume()
    await settle()
    XCTAssertEqual(rig.startsCount("a"), 1, "it waited for the start that was dropped")
    XCTAssertEqual(rig.startsCount("b"), 1)
    XCTAssertEqual(rig.lastStart("a")?.hostTime, rig.lastStart("b")?.hostTime)
  }

  func testTheStallWaitIsOnWhileAPictureIsInFullScreenAndOffAgainWhenItComesBack() async throws {
    let rig = try await started()
    XCTAssertFalse(rig.fake("a").waitsToMinimizeStalling)
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    XCTAssertTrue(rig.fake("a").waitsToMinimizeStalling)
    XCTAssertFalse(rig.fake("b").waitsToMinimizeStalling)
    rig.model.exitFullScreen()
    XCTAssertFalse(rig.fake("a").waitsToMinimizeStalling)
  }

  func testAPictureTheViewerPausedInFullScreenKeepsEveryPictureStillAfterTheBackground() async throws {
    let rig = try await started()
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    rig.fake("a").pause()
    rig.model.scenePhaseChanged(.background)
    rig.model.exitFullScreen()
    rig.model.resume()
    await settle()
    XCTAssertTrue(rig.together.isOn)
    XCTAssertFalse(rig.together.viewerWantsPlay)
    XCTAssertTrue(["a", "b"].allSatisfy { !rig.fake($0).wantsToPlay }, "a picture played")
    XCTAssertEqual(rig.startsCount("a"), 1)
    XCTAssertEqual(rig.startsCount("b"), 1)
  }

  func testAPlayingPictureInFullScreenStartsWithTheOtherOnceAfterTheBackground() async throws {
    let rig = try await started()
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    rig.fake("a").pause()
    rig.model.scenePhaseChanged(.background)
    rig.fake("a").play()
    rig.model.exitFullScreen()
    rig.model.resume()
    await settle()
    XCTAssertTrue(rig.together.isOn)
    XCTAssertEqual(rig.startsCount("a"), 2, "one start for the return")
    XCTAssertEqual(rig.startsCount("b"), 2)
    XCTAssertEqual(rig.lastStart("a")?.hostTime, rig.lastStart("b")?.hostTime)
  }

  func testAPictureOpenedInFullScreenDuringTheStartPlaysWhenTheStartIsDone() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    rig.fake("b").prerollHangs = true
    await rig.turnOn()
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    await rig.rig.advance(10.2)
    XCTAssertTrue(rig.fake("a").wantsToPlay, "the picture in full screen stayed paused")
    rig.model.exitFullScreen()
    await settle()
    XCTAssertTrue(rig.together.viewerWantsPlay)
    XCTAssertTrue(rig.fake("a").wantsToPlay)
  }

  func testComingBackFromFullScreenBeforeTheStartIsDoneIsNotAPause() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    rig.fake("b").prerollHangs = true
    await rig.turnOn()
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    rig.model.exitFullScreen()
    await settle()
    XCTAssertTrue(rig.together.viewerWantsPlay)
    await rig.rig.advance(10.2)
    XCTAssertEqual(rig.startsCount("a"), 1)
    XCTAssertTrue(rig.fake("a").wantsToPlay)
  }
}
