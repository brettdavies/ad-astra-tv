import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

/// The Short Version chosen before the video opened.
@MainActor
final class ShortVersionStartTests: XCTestCase {
  private static let options = WatchOptions(showsOffer: false, startAt: 0, startsShortVersion: true)

  private func place(_ rig: StartOfferRig) -> Double? { rig.moments.places.place(for: rig.model.video.id) }

  func testItBeginsAfterTheFirstFrameKeepsTheSavedPlaceAndDoesNotBeginAgainOnceStopped() async throws {
    let rig = try await StartOfferRig.make(options: Self.options, place: 2700, firstFrame: false, test: self)
    let reel = try XCTUnwrap(rig.model.feature(ShortVersion.self))
    await rig.tick(2)
    XCTAssertFalse(reel.isRunning, "it began before the first frame")

    rig.player.send(.firstFrame)
    await rig.tick()
    XCTAssertTrue(reel.isRunning)
    await rig.finishFades()
    XCTAssertEqual(place(rig), 2700)

    reel.stop()
    await rig.tick()
    XCTAssertFalse(reel.isRunning, "it began again")
  }

  func testWithNoReelInTimeTheVideoPlaysOnAndOnlyALongViewingReplacesTheSavedPlace() async throws {
    let rig = try await StartOfferRig.make(options: Self.options, place: 2700, fileArrives: false, test: self)
    let reel = try XCTUnwrap(rig.model.feature(ShortVersion.self))
    await rig.playing()
    await rig.tick(20)
    await rig.deliverFile()
    await rig.tick()

    XCTAssertTrue(reel.isOffered, "the file did not arrive")
    XCTAssertFalse(reel.isRunning, "it began long after the viewer asked")
    XCTAssertEqual(place(rig), 2700)

    await rig.tick(Int(MomentsJump.keepSeconds))
    XCTAssertNotEqual(place(rig), 2700, "a long viewing saved no place")
  }

  func testAReelThatFailsLeavesTheSavedPlaceAndTheViewersOwnMoveReplacesIt() async throws {
    let rig = try await StartOfferRig.make(options: Self.options, place: 2700, firstFrame: false, test: self)
    rig.player.seeksSucceed = false
    rig.player.send(.firstFrame)
    await rig.playing()
    await rig.tick()
    await rig.finishFades()
    XCTAssertEqual(rig.model.feature(ShortVersion.self)?.isRunning, false, "the reel did not fail")

    await rig.tick(20)
    XCTAssertEqual(place(rig), 2700, "a viewing that the viewer did not choose took the saved place")

    rig.model.userMoved(to: 400)
    rig.player.position = 400
    await rig.tick(20)
    XCTAssertNotEqual(place(rig), 2700, "the viewer's own place was not saved")
  }

  func testAPauseMadeWhileItWaitsForItsLaunchFileStillHoldsOnceItBeginsByItself() async throws {
    let rig = try await StartOfferRig.make(options: Self.options, fileArrives: false, test: self)
    let reel = try XCTUnwrap(rig.model.feature(ShortVersion.self))
    await rig.playing()
    rig.player.pause()
    await rig.deliverFile()
    await rig.tick()
    await rig.finishFades()

    XCTAssertTrue(reel.isRunning, "it did not begin by itself")
    XCTAssertFalse(rig.player.wantsToPlay)
  }

  func testAMoveBeforeItBeginsLetsThisViewingSaveItsPlace() async throws {
    let rig = try await StartOfferRig.make(options: Self.options, place: 2700, firstFrame: false, test: self)
    rig.model.userMoved(to: 400)
    rig.player.position = 400
    rig.player.send(.firstFrame)
    await rig.playing()
    await rig.tick(20)

    XCTAssertEqual(rig.model.feature(ShortVersion.self)?.isRunning, false, "it began after the viewer moved")
    XCTAssertNotEqual(place(rig), 2700, "the viewing saved no place")
  }

  func testItBeginsAtTheReadyAndFirstFrameEventsWithoutATick() async throws {
    let rig = try await StartOfferRig.make(options: Self.options, firstFrame: false, test: self)
    let reel = try XCTUnwrap(rig.model.feature(ShortVersion.self))
    rig.player.send(.firstFrame)
    await settle()
    XCTAssertFalse(reel.isRunning, "it began before the player was ready")
    rig.player.send(.ready)
    await settle()
    XCTAssertTrue(reel.isRunning)
  }
}
