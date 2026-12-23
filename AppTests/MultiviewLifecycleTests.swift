import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class MultiviewLifecycleTests: XCTestCase {
  private func started(_ count: Int = 4) async throws -> MultiviewRig {
    let rig = try MultiviewRig(live: MultiviewVideos.live(count), test: self)
    rig.start()
    rig.show()
    await settle()
    return rig
  }

  func testPlayPauseActsOnlyOnTheTileWithTheSound() async throws {
    let rig = try await started()
    rig.model.moved(to: "v2")
    rig.model.togglePlayPause()
    XCTAssertEqual(rig.made.all.filter { !$0.wantsToPlay }.count, 1)
    XCTAssertFalse(rig.fake("v2").wantsToPlay)
    rig.model.togglePlayPause()
    XCTAssertTrue(rig.fake("v2").wantsToPlay)
  }

  func testGoingToTheBackgroundPausesEveryTileAndReturningPlaysThemAtTheLiveEdge() async throws {
    let rig = try await started()
    for tile in rig.model.tiles { rig.fake(tile.id).seekableRange = 0 ... 100 }
    rig.model.scenePhaseChanged(.background)
    XCTAssertTrue(rig.made.all.allSatisfy { !$0.wantsToPlay })
    rig.model.resume()
    await settle()
    XCTAssertTrue(rig.made.all.allSatisfy(\.wantsToPlay))
    XCTAssertTrue(rig.made.all.allSatisfy { $0.seekTargets.last == 100 })
  }

  func testATileThePausedByTheViewerStaysPausedAfterTheBackground() async throws {
    let rig = try await started()
    rig.model.moved(to: "v2")
    rig.model.togglePlayPause()
    rig.model.scenePhaseChanged(.background)
    rig.model.resume()
    XCTAssertFalse(rig.fake("v2").wantsToPlay)
    XCTAssertTrue(rig.fake("v1").wantsToPlay)
  }

  func testTheCountDoesNotMoveInTheBackground() async throws {
    let rig = try await started()
    rig.fake("v1").state = .waiting
    rig.model.scenePhaseChanged(.background)
    await rig.tick(30)
    XCTAssertEqual(rig.tile("v1").phase, .playing)
    XCTAssertEqual(rig.made.all.count, 4)
  }

  func testLeftAloneForEightSecondsTheTitlesLeaveAndAnyMoveBringsThemBack() async throws {
    let rig = try await started()
    XCTAssertFalse(rig.model.isIdle)
    await rig.time.advance(by: 7)
    await settle()
    XCTAssertFalse(rig.model.isIdle)
    await rig.time.advance(by: 1)
    await settle()
    XCTAssertTrue(rig.model.isIdle)
    XCTAssertFalse(rig.model.holdsTitles)
    rig.model.moved(to: "v2")
    XCTAssertFalse(rig.model.isIdle)
    XCTAssertTrue(rig.model.holdsTitles)
  }

  func testWhileTimersAreHeldTheTitlesNeverLeave() async throws {
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), test: self)
    rig.holdsTimers = true
    rig.start()
    await rig.time.advance(by: 60)
    await settle()
    XCTAssertFalse(rig.model.isIdle)
    XCTAssertTrue(rig.model.holdsTitles)
  }

  func testATileShowsItsSpinnerAfterTwoSecondsUntilItsPictureArrives() async throws {
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), test: self)
    rig.start()
    await settle()
    await rig.time.advance(by: 1.9)
    await settle()
    XCTAssertFalse(rig.tile("v1").showsSpinner)
    await rig.time.advance(by: 0.2)
    await settle()
    XCTAssertTrue(rig.tile("v1").showsSpinner)
    rig.tile("v1").pictureChanged(true)
    XCTAssertFalse(rig.tile("v1").showsSpinner)
    XCTAssertTrue(rig.tile("v1").showsPicture)
  }

  func testAPictureIsNeverShownWhileTheTileIsDetached() async throws {
    let rig = try await started(2)
    rig.tile("v1").setAttached(false)
    rig.tile("v1").pictureChanged(true)
    XCTAssertFalse(rig.tile("v1").showsPicture)
    rig.tile("v1").setAttached(true)
    rig.tile("v1").pictureChanged(true)
    XCTAssertTrue(rig.tile("v1").showsPicture)
  }
}
