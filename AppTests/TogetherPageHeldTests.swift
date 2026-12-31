import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class TogetherPageHeldTests: XCTestCase {
  private func makeRig(scrubbed: Set<String> = [], unsigned: Set<String> = []) throws -> TogetherPageRig {
    let rig = try TogetherPageRig(ids: ["a", "b", "c"], test: self)
    try rig.serveFiles(scrubbed: scrubbed, unsigned: unsigned)
    return rig
  }

  func testALaunchWhoseFileIsNotSignedOffIsLeftOutAndTheOthersStart() async throws {
    let rig = try makeRig(unsigned: ["c"])
    let multiview = try await rig.opened(choosing: ["a", "b", "c"])
    rig.giveDates(to: ["a", "b", "c"])

    await rig.walk(9)
    XCTAssertFalse(multiview.together.isOn)
    XCTAssertTrue(rig.fake("a").seekTargets.isEmpty, "a picture started before ten seconds")
    await rig.walkUntilStarted(multiview)

    XCTAssertTrue(multiview.together.isOn)
    rig.assertLinedUp(["a", "b"])
    XCTAssertTrue(rig.fake("c").seekTargets.isEmpty)
    XCTAssertEqual(multiview.tile("c")?.phase, .cannotPlay)
  }

  func testLaunchesWithoutAnExactLiftoffLineUpLikeTheRestAndTheLineSaysSo() async throws {
    let rig = try makeRig()
    await rig.openPage()
    XCTAssertNil(rig.model.togetherApartLine, "the line showed before any file was read")
    rig.choose(["a", "b", "c"])
    await rig.sync()
    XCTAssertEqual(rig.model.togetherApartLine, TogetherWords.apartLine)
    let multiview = try await rig.start()
    rig.giveDates(to: ["a", "b", "c"])

    await rig.walk(1)

    XCTAssertTrue(multiview.together.isOn)
    rig.assertLinedUp(["a", "b", "c"])
    XCTAssertNotEqual(multiview.tile("c")?.phase, .cannotPlay)
  }

  func testAPictureThatFailsWhileLinedUpDoesNotKeepTheOthersFromStartingTogether() async throws {
    let rig = try makeRig()
    let multiview = try await rig.opened(choosing: ["a", "b", "c"])
    rig.giveDates(to: ["a", "b"])
    await settle()
    XCTAssertTrue(multiview.together.isOn)
    XCTAssertNotNil(rig.fake("c").fixedPoint)
    rig.fake("c").send(.failed("the picture failed"))
    await settle()
    XCTAssertEqual(multiview.tile("c")?.phase, .cannotPlay)

    await rig.walk(1)

    XCTAssertTrue(multiview.together.isOn, "the others waited for a picture that cannot play")
    rig.assertLinedUp(["a", "b"])
    XCTAssertTrue(rig.fake("c").seekTargets.isEmpty)
    XCTAssertTrue(multiview.tile("c")?.isCovered ?? false)
  }

  func testWhenOnlyOnePictureCanStillPlayItPlaysAtOnceFromThirtySecondsBeforeItsLiftoff() async throws {
    let rig = try makeRig()
    let multiview = try await rig.opened(choosing: ["a", "b", "c"])
    rig.giveDates(to: ["a"])
    rig.fake("b").send(.failed("the picture failed"))
    rig.fake("c").send(.failed("the picture failed"))
    await settle()

    await rig.walk(1)

    XCTAssertTrue(multiview.together.isOn)
    XCTAssertFalse(multiview.holdsStart)
    XCTAssertTrue(rig.fake("a").wantsToPlay, "the one picture left stayed still")
    XCTAssertEqual(rig.fake("a").position, TogetherPageRig.leadIn - 30, accuracy: 0.5)
  }

  func testTheOnePictureLeftThatNeverLoadsIsTriedAgainAndDoesNotStartInTheBackground() async throws {
    let rig = try makeRig()
    let multiview = try await rig.opened(choosing: ["a", "b"])
    rig.giveDates(to: ["a"])
    rig.fake("a").loadHangs = true
    rig.fake("b").send(.failed("the picture failed"))
    await rig.walk(9)
    XCTAssertTrue(multiview.together.isOn)
    XCTAssertEqual(multiview.tile("a")?.phase, .opening, "it did not wait for its place")
    XCTAssertFalse(rig.fake("a").wantsToPlay, "it played before it had its place")

    multiview.scenePhaseChanged(.background)
    rig.fake("a").loadHangs = false
    rig.fake("a").send(.ready)
    await rig.walk(3)
    XCTAssertFalse(rig.fake("a").wantsToPlay, "it started in the background")

    rig.fake("a").loadHangs = true
    multiview.resume()
    await rig.walk(LaunchTogether.holdSeconds + 1)
    XCTAssertFalse(multiview.holdsStart, "the start is still held")
    XCTAssertEqual(multiview.tile("a")?.phase, .reconnecting, "it was not tried again")
    XCTAssertTrue(multiview.tile("a")?.isCovered ?? false, "it shows a picture that never loaded")
  }

  func testALateFirstFrameFromAHandedOverPictureDoesNotLiftItsStill() async throws {
    let rig = try makeRig()
    let multiview = try await rig.opened(choosing: ["a", "b", "c"])
    rig.fake("c").loadHangs = true
    rig.giveDates(to: ["a", "b", "c"])
    await rig.walk(12)
    _ = await waitUntil { multiview.tile("c")?.phase == .reconnecting }
    XCTAssertEqual(multiview.tile("c")?.phase, .reconnecting)

    rig.fake("c").send(.firstFrame)
    await settle()

    XCTAssertEqual(multiview.tile("c")?.phase, .reconnecting)
    XCTAssertTrue(multiview.tile("c")?.isCovered ?? false, "the still left a picture that is being handed over")
  }

  func testNothingStartsWhileTheAppIsInTheBackgroundAndThePicturesLineUpOnceItIsBack() async throws {
    let rig = try makeRig()
    let multiview = try await rig.opened(choosing: ["a", "b"])
    multiview.scenePhaseChanged(.background)
    rig.giveDates(to: ["a", "b"])
    await rig.walk(1)
    XCTAssertFalse(multiview.together.isOn, "it started behind the Home Screen")
    XCTAssertTrue(["a", "b"].allSatisfy { rig.fake($0).seekTargets.isEmpty && !rig.fake($0).wantsToPlay })
    multiview.resume()
    await rig.walkUntilStarted(multiview)
    XCTAssertTrue(multiview.together.isOn, "it did not start once the app was back")
    rig.assertLinedUp(["a", "b"])
  }

  func testBackLeavesAtAnyMomentOfTheHold() async throws {
    let rig = try makeRig(scrubbed: ["c"])
    _ = try await rig.opened(choosing: ["a", "b", "c"])
    rig.giveDates(to: ["a", "b", "c"])
    await rig.walk(4)

    rig.model.exitPressedOnSplit()

    XCTAssertEqual(rig.model.screen.name, "launchTogether")
    XCTAssertNil(rig.model.multiview)
    XCTAssertEqual(rig.together.choices.ids, ["a", "b", "c"])
  }
}
