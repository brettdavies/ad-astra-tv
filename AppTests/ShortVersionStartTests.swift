import AdAstraCore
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

  func testWithNoReelInTimeTheVideoPlaysOnAndTheSavedPlaceStays() async throws {
    let rig = try await StartOfferRig.make(options: Self.options, place: 2700, fileArrives: false, test: self)
    let reel = try XCTUnwrap(rig.model.feature(ShortVersion.self))
    await rig.playing()
    await rig.tick(20)
    await rig.deliverFile()
    await rig.tick()

    XCTAssertTrue(reel.isOffered, "the file did not arrive")
    XCTAssertFalse(reel.isRunning, "it began long after the viewer asked")
    rig.model.close()
    XCTAssertEqual(place(rig), 2700)
  }
}
