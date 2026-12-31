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

  func testAVideoThatCannotPlayIsLeftOutOfTheSharedStart() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], failing: ["b"], test: self)
    XCTAssertEqual(rig.tile("b").phase, .cannotPlay)
    await rig.turnOn()
    XCTAssertTrue(rig.fake("a").wantsToPlay, "it waited for the video that cannot play")
    XCTAssertNil(rig.fake("b").group)
    XCTAssertEqual(rig.clock("a"), -30, accuracy: 0.001)
  }

  func testTurningItOffWhileAVideoIsReconnectingLeavesItPlayingWhenItComesBack() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    let old = rig.fake("b")
    old.loadHangs = true
    await rig.turnOn()
    await rig.rig.tick(11)
    await rig.reach(.reconnecting, of: "b")
    await rig.perform(.remove)
    XCTAssertFalse(rig.together.isOn)
    old.send(.state(.playing))
    old.send(.firstFrame)
    await settle()
    XCTAssertEqual(rig.tile("b").phase, .reconnecting)
    let candidate = try await rig.comeBack(Flights.b)
    XCTAssertTrue(candidate.wantsToPlay)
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

  func testComingBackFromFullScreenBringsTheOthersToItsPlaceAndItsPauseHolds() async throws {
    let rig = try await started()
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    let others = rig.clock("b")
    rig.fake("a").position += 60
    rig.fake("a").pause()
    XCTAssertTrue(rig.fake("b").wantsToPlay, "full screen paused the others")
    XCTAssertEqual(rig.clock("b"), others)
    rig.model.exitFullScreen()
    await settle()
    XCTAssertEqual(rig.clock("b"), rig.clock("a"), accuracy: 0.001)
    XCTAssertFalse(["a", "b"].contains { rig.fake($0).wantsToPlay })
    XCTAssertFalse(rig.together.viewerWantsPlay)
  }

  func testAfterHomeAllGoToThePlaceTheyWereLeftAtBeforeTheyPlay() async throws {
    let rig = try await started()
    let left = rig.clock("a")
    rig.model.scenePhaseChanged(.background)
    rig.fake("b").position -= 0.8
    var told: [String] = []
    for id in ["a", "b"] { rig.fake(id).log = { told.append("\($0) \(id)") } }
    rig.model.resume()
    await settle()
    await rig.rig.advance(0.05)
    XCTAssertEqual(told, ["seek a", "play a"])
    XCTAssertEqual(rig.clock("a"), left, accuracy: 0.001)
    XCTAssertEqual(rig.clock("b"), left, accuracy: 0.001)
  }

  func testThePlaceAtLeavingIsUsedOnce() async throws {
    let rig = try await started()
    rig.model.scenePhaseChanged(.background)
    rig.model.resume()
    await settle()
    await rig.rig.advance(0.05)
    await rig.play(20)
    let moves = rig.movesByTheApp
    rig.together.resumeAfterInterruption()
    await settle()
    XCTAssertEqual(rig.movesByTheApp, moves, "a later sound interruption went back")
  }

  func testComingBackWithFullScreenOpenLeavesItsVideoWhereItIs() async throws {
    let rig = try await started()
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    rig.set("a", clock: 200)
    rig.model.scenePhaseChanged(.background)
    rig.model.resume()
    await settle()
    await rig.rig.advance(8.1)
    XCTAssertEqual(rig.clock("a"), 200, accuracy: 0.001)
  }

  func testComingBackFromFullScreenWithAPlainVideoStartsAllAgainAtItsMoment() async throws {
    let rig = try await started()
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    let plain = FakePlayer()
    plain.dateOrigin = Flights.a.origin
    plain.duration = Double(Flights.a.duration)
    plain.position = Flights.a.leadIn + 500
    plain.play()
    rig.model.playerSwapped(from: rig.fake("a"), to: plain)
    rig.model.exitFullScreen()
    await settle()
    XCTAssertNotNil(plain.fixedPoint)
    XCTAssertEqual(rig.clock("a"), 500, accuracy: 0.001)
    XCTAssertEqual(rig.clock("b"), 500, accuracy: 0.001)
  }

  func testGoingToTheBackgroundDuringTheStartDropsItAndComingBackStartsThePicturesTogether() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    rig.fake("b").loadHangs = true
    await rig.turnOn()
    XCTAssertNotNil(rig.together.run)
    rig.model.scenePhaseChanged(.background)
    XCTAssertNil(rig.together.run)
    rig.fake("b").loadHangs = false
    rig.model.resume()
    await settle()
    XCTAssertTrue(["a", "b"].allSatisfy { rig.fake($0).wantsToPlay })
    XCTAssertEqual(rig.clock("a"), -30, accuracy: 0.001)
    XCTAssertEqual(rig.clock("b"), -30, accuracy: 0.001)
  }

  func testAVideoTheViewerPausedInFullScreenKeepsEveryVideoStillAfterTheBackground() async throws {
    let rig = try await started()
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    rig.fake("a").pause()
    rig.model.scenePhaseChanged(.background)
    rig.model.exitFullScreen()
    rig.model.resume()
    await settle()
    XCTAssertTrue(rig.together.isOn)
    XCTAssertFalse(rig.together.viewerWantsPlay)
    XCTAssertTrue(["a", "b"].allSatisfy { !rig.fake($0).wantsToPlay }, "a video played")
  }

  func testPlayPressedInFullScreenOverAPausedGroupPlaysTheOthers() async throws {
    let rig = try await started()
    rig.model.togglePlayPause()
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    rig.fake("a").play()
    XCTAssertFalse(rig.fake("b").wantsToPlay)
    rig.model.exitFullScreen()
    await settle()
    XCTAssertTrue(rig.fake("b").wantsToPlay)
  }

  func testAVideoOpenedWhileTheOthersLoadPlaysFromTheStartAndBackKeepsItsPlace() async throws {
    let rig = try await startingWithOneStillLoading()
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    await settle()
    XCTAssertEqual(rig.clock("a"), -30, accuracy: 0.001)
    XCTAssertTrue(rig.fake("a").wantsToPlay, "it waited for the others")
    await rig.play(5)
    await load("b", in: rig)
    rig.model.exitFullScreen()
    await settle()
    assertAllPlay(at: -25, in: rig)
  }

  func testBackWhileTheOthersStillLoadBringsThemToTheOpenedVideo() async throws {
    let rig = try await startingWithOneStillLoading()
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    await settle()
    await rig.play(5)
    rig.model.exitFullScreen()
    await load("b", in: rig)
    assertAllPlay(at: -25, in: rig)
  }

  func testBackBeforeTheOpenedVideoGotThereStartsAllTogether() async throws {
    let rig = try await startingWithOneStillLoading()
    rig.fake("a").holdsSeeks = true
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    await settle()
    rig.model.exitFullScreen()
    rig.fake("a").holdsSeeks = false
    await load("b", in: rig)
    rig.fake("a").releaseHeldSeeks()
    await settle()
    assertAllPlay(at: -30, in: rig)
  }

  func testBackBeforeTheOpenedVideoGotThereAfterTheStartStartsAllTogether() async throws {
    let rig = try await startingWithOneStillLoading()
    rig.fake("a").holdsSeeks = true
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    await load("b", in: rig)
    rig.fake("a").holdsSeeks = false
    rig.model.exitFullScreen()
    await settle()
    rig.fake("a").releaseHeldSeeks()
    await rig.rig.advance(1.1)
    assertAllPlay(at: -30, in: rig)
  }

  func testAVideoThatLoadsFirstInFullScreenPlaysFromTheStart() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    rig.fake("a").loadHangs = true
    rig.fake("b").loadHangs = true
    await rig.turnOn()
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    await load("a", in: rig)
    XCTAssertEqual(rig.clock("a"), -30, accuracy: 0.001)
    XCTAssertTrue(rig.fake("a").wantsToPlay, "it waited for the others")
  }

  func testBackBeforeAVideoOpenedDuringTheMoveLandsStartsAllAtTheStart() async throws {
    let rig = try await startingWithOneStillLoading()
    rig.fake("a").holdsSeeks = true
    rig.fake("b").loadHangs = false
    rig.fake("b").send(.ready)
    await settle()
    rig.fake("a").releaseHeldSeeks()
    await settle()
    XCTAssertEqual(rig.together.run?.isMoving, true)
    // The move has reached the other video and not yet this one.
    rig.fake("a").position = 0
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    await settle()
    rig.fake("a").holdsSeeks = false
    rig.model.exitFullScreen()
    await settle()
    await rig.rig.advance(1.1)
    assertAllPlay(at: -30, in: rig)
  }

  func testAVideoInFullScreenStaysWhereItIsWhenTheOtherOneGivesUp() async throws {
    let rig = try await startingWithOneStillLoading()
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    await settle()
    await rig.play(5)
    await rig.rig.advance(5.2)
    XCTAssertNil(rig.together.run, "it waited for a move nobody was sent")
    XCTAssertEqual(rig.clock("a"), -25, accuracy: 0.001)
    XCTAssertTrue(rig.fake("a").wantsToPlay)
  }

  func testAPauseInFullScreenHoldsWhenTheOtherVideoGivesUp() async throws {
    let rig = try await startingWithOneStillLoading()
    _ = try XCTUnwrap(rig.model.enterFullScreen("a"))
    await settle()
    rig.fake("a").pause()
    await rig.rig.advance(10.2)
    XCTAssertNil(rig.together.run)
    XCTAssertFalse(rig.fake("a").wantsToPlay, "it was started again")
  }
}

extension LaunchTogetherAwayTests {
  private func startingWithOneStillLoading() async throws -> TogetherRig {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    rig.fake("b").loadHangs = true
    await rig.turnOn()
    return rig
  }

  private func load(_ id: String, in rig: TogetherRig) async {
    rig.fake(id).loadHangs = false
    rig.fake(id).send(.ready)
    await rig.rig.advance(1.1)
  }

  private func assertAllPlay(at clock: Double, in rig: TogetherRig, line: UInt = #line) {
    for id in ["a", "b"] {
      XCTAssertEqual(rig.clock(id), clock, accuracy: 0.001, id, line: line)
      XCTAssertTrue(rig.fake(id).wantsToPlay, "\(id) stands paused", line: line)
    }
  }
}
