import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MultiviewSelectLabelTests: XCTestCase {
  private func started(_ count: Int, holdsStart: Bool = false) async throws -> MultiviewRig {
    let rig = try MultiviewRig(live: MultiviewVideos.live(count), test: self)
    rig.model.holdsStart = holdsStart
    rig.start()
    rig.show()
    await settle()
    return rig
  }

  private func assertSelectOpensTheControls(_ rig: MultiviewRig, on id: String, file: StaticString = #filePath, line: UInt = #line) {
    let tile = rig.tile(id)
    XCTAssertFalse(rig.model.promisesFullScreen(tile), "Full Screen showed for \(tile.phase)", file: file, line: line)
    XCTAssertFalse(rig.model.pressed(id), "Select went full screen on \(tile.phase)", file: file, line: line)
    XCTAssertTrue(rig.model.controls.isOpen, file: file, line: line)
  }

  func testWithTheControlsClosedSelectOnAPlayingPictureGoesFullScreenAndFullScreenShows() async throws {
    for count in 2 ... 4 {
      let rig = try await started(count)
      XCTAssertTrue(rig.model.showsFullScreenHint, "\(count) pictures")
      XCTAssertTrue(rig.model.pressed("v1"), "\(count) pictures")
    }
  }

  func testWithTheControlsOpenOverTwoToFourSelectMovesIntoThemAndFullScreenIsHiddenWhileDoneShows() async throws {
    for count in 2 ... 4 {
      let rig = try await started(count)
      rig.model.downPressed(on: "v\(count)")
      rig.model.moved(to: "v\(count)")
      XCTAssertTrue(rig.model.controls.isOpen, "\(count) pictures")
      XCTAssertFalse(rig.model.promisesFullScreen(rig.tile("v1")), "\(count) pictures")
      XCTAssertTrue(rig.model.canCloseControls, "\(count) pictures: no Done")
      XCTAssertFalse(rig.model.pressed("v\(count)"), "\(count) pictures: Select went full screen over the controls")
      XCTAssertEqual(rig.model.focusRequest?.target.isInControls, true, "\(count) pictures")
      XCTAssertTrue(rig.model.closeControlsOnBack(), "\(count) pictures: Back did not close the controls")
    }
  }

  func testWithOnePictureAloneBackLeavesSoNoDoneShowsAndSelectOnItGoesFullScreen() async throws {
    let rig = try await started(1)
    XCTAssertTrue(rig.model.controls.isOpen)
    XCTAssertFalse(rig.model.canCloseControls, "Done would lie: Back leaves Multiview")
    XCTAssertFalse(rig.model.closeControlsOnBack())
    XCTAssertTrue(rig.model.promisesFullScreen(rig.tile("v1")))
    XCTAssertTrue(rig.model.pressed("v1"))
  }

  func testAReconnectingPictureOpensTheControlsOnSelectAndFullScreenHides() async throws {
    let rig = try await started(2)
    rig.fake("v1").fail("down")
    _ = await rig.candidate(3)
    XCTAssertEqual(rig.tile("v1").phase, .reconnecting)
    XCTAssertFalse(rig.model.showsFullScreenHint)
    assertSelectOpensTheControls(rig, on: "v1")
  }

  func testAnEndedPictureOpensTheControlsOnSelectAndFullScreenHides() async throws {
    let rig = try await started(2)
    await rig.publish(live: 2)
    await rig.publish(live: 2, ended: ["v1"])
    XCTAssertEqual(rig.tile("v1").phase, .ended)
    assertSelectOpensTheControls(rig, on: "v1")
  }

  func testAPictureThatCannotPlayOpensTheControlsOnSelectAndFullScreenHides() async throws {
    let recording = MultiviewVideos.video("rec", minutesAgo: 600, live: false)
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), first: recording, test: self)
    rig.start()
    rig.fake("rec").fail("bad")
    await settle()
    XCTAssertEqual(rig.tile("rec").phase, .cannotPlay)
    assertSelectOpensTheControls(rig, on: "rec")
  }

  func testTheLabelFollowsTheFocusedPictureAsFocusMovesBetweenAGoodOneAndABadOne() async throws {
    let rig = try await started(2)
    rig.fake("v2").fail("down")
    _ = await rig.candidate(3)
    XCTAssertTrue(rig.model.showsFullScreenHint)
    rig.model.moved(to: "v2")
    XCTAssertFalse(rig.model.showsFullScreenHint, "Full Screen showed with focus on a picture Select cannot open")
    rig.model.moved(to: "v1")
    XCTAssertTrue(rig.model.showsFullScreenHint)
  }

  func testWhileAStartLinesUpSelectGoesFullScreenAndGivesItUpSoFullScreenStaysHiddenUntilItEnds() async throws {
    for holdsStart in [true, false] {
      let rig = try await started(2, holdsStart: holdsStart)
      rig.model.turnOnTogetherWhenReady()
      XCTAssertFalse(rig.model.showsFullScreenHint, "holdsStart \(holdsStart): it showed while lining up")
      XCTAssertTrue(rig.model.pressed("v1"), "holdsStart \(holdsStart): Select did not go full screen")
      XCTAssertNotNil(rig.model.enterFullScreen("v1"))

      await rig.advance(MultiviewModel.togetherPollSeconds)
      XCTAssertFalse(rig.model.isLiningUp, "holdsStart \(holdsStart): the lining up went on")
      XCTAssertFalse(rig.model.holdsStart, "holdsStart \(holdsStart): the held start went on")
    }
  }

  func testTheLabelComesBackWhenTheWaitGivesUpWithNothingPressed() async throws {
    let rig = try await started(2)
    rig.model.turnOnTogetherWhenReady()
    XCTAssertFalse(rig.model.showsFullScreenHint)
    for _ in 0 ... Int(MultiviewModel.togetherWaitSeconds / MultiviewModel.togetherPollSeconds) {
      await rig.advance(MultiviewModel.togetherPollSeconds)
    }
    XCTAssertFalse(rig.model.isLiningUp)
    XCTAssertTrue(rig.model.showsFullScreenHint)
  }

  func testASelectRightAfterTheControlsCloseByThemselvesDoesNothingYetTheLabelShowsAndASecondPressWorks() async throws {
    let rig = try await started(2)
    rig.model.downPressed(on: "v2")
    await rig.advance(ControlRules.closeSeconds + 0.1)
    XCTAssertFalse(rig.model.controls.isOpen)
    XCTAssertTrue(rig.model.showsFullScreenHint, "the label hid within the second Select is lost")
    XCTAssertFalse(rig.model.pressed("v1"), "a press in the first second did something")
    XCTAssertFalse(rig.model.controls.isOpen)

    await rig.advance(ControlRules.lateSelectSeconds)
    XCTAssertTrue(rig.model.pressed("v1"))
  }
}
