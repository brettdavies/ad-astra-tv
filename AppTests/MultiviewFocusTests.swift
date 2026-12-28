import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MultiviewFocusTests: XCTestCase {
  private func started(_ count: Int) async throws -> MultiviewRig {
    let rig = try MultiviewRig(live: MultiviewVideos.live(count), test: self)
    rig.start()
    rig.show()
    await settle()
    await rig.publish(live: count)
    return rig
  }

  func testFocusMovingBetweenPicturesMovesTheSound() async throws {
    let rig = try await started(4)
    rig.model.focusMoved(to: .tile("v1"))
    rig.model.focusMoved(to: .tile("v2"))
    XCTAssertEqual(rig.model.soundID, "v2")
    XCTAssertEqual(rig.unmuted, ["v2"])
  }

  func testFirstFocusOnAPictureWithoutTheSoundIsSentBackToTheOneWithIt() async throws {
    let rig = try await started(4)
    rig.model.focusMoved(to: .tile("v3"))
    XCTAssertEqual(rig.model.soundID, "v1")
    XCTAssertEqual(rig.model.focusRequest?.target, .tile("v1"))
  }

  func testFocusMovingUpFromTheControlsOntoAnotherPictureMovesTheSoundToIt() async throws {
    let rig = try await started(4)
    rig.model.focusMoved(to: .tile("v1"))
    rig.model.downPressed(on: "v4")
    rig.model.focusMoved(to: .row("old1"))
    rig.model.focusMoved(to: .tile("v3"))
    XCTAssertEqual(rig.model.soundID, "v3")
    XCTAssertEqual(rig.unmuted, ["v3"])
    XCTAssertEqual(rig.model.controls.subjectID, "v3")
    XCTAssertTrue(rig.model.controls.isOpen)
  }

  func testDownFromAPictureWhoseOnlyButtonIsRemoveGoesOnToTheVideosAndUpFromThemReachesIt() async throws {
    let rig = try await started(2)
    rig.model.focusMoved(to: .tile("v1"))
    rig.model.downPressed(on: "v1")
    rig.model.focusMoved(to: .row("old1"))
    rig.fake("v1").fail("down")
    await settle()
    rig.model.refreshControls()
    XCTAssertEqual(rig.model.controls.buttons, [.remove])
    rig.model.focusMoved(to: .button(.remove))
    let before = rig.model.focusRequest
    rig.model.focusMoved(to: .tile("v1"))
    rig.model.focusMoved(to: .button(.remove))
    XCTAssertNotEqual(rig.model.focusRequest, before, "focus stayed on Remove")
    XCTAssertEqual(rig.model.focusRequest?.target, .row("old1"))
  }

  func testTheOutlineStaysClearWhileFocusIsInTheControls() async throws {
    let rig = try await started(4)
    rig.model.focusMoved(to: .tile("v1"))
    rig.model.downPressed(on: "v4")
    rig.model.focusMoved(to: .row("old1"))
    XCTAssertFalse(rig.model.quietsOutline)
  }

  func testFocusLeavingAControlThatIsGoneForAPictureGoesBackToThePictureWithTheSoundAndLeavesTheSoundAlone() async throws {
    let rig = try await started(4)
    rig.model.focusMoved(to: .tile("v1"))
    rig.model.downPressed(on: "v4")
    rig.model.focusMoved(to: .button(.makeLarge))
    let before = rig.model.focusRequest
    rig.model.focusMoved(to: .tile("v3"))
    XCTAssertEqual(rig.model.soundID, "v1")
    XCTAssertEqual(rig.model.focusRequest?.target, .tile("v1"))
    XCTAssertNotEqual(rig.model.focusRequest, before)
  }

  func testFocusMovingFromAButtonOntoTheSoundPictureLeavesTheControlsOpenAndRequestsNothing() async throws {
    let rig = try await started(4)
    rig.model.focusMoved(to: .tile("v1"))
    rig.model.downPressed(on: "v4")
    rig.model.focusMoved(to: .button(.watchFromStart))
    let before = rig.model.focusRequest
    rig.model.focusMoved(to: .tile("v1"))
    XCTAssertEqual(rig.model.focusRequest, before)
    XCTAssertTrue(rig.model.controls.isOpen)
  }

  func testAPictureEndingWhileFocusIsOnAButtonLeavesFocusWhereItIs() async throws {
    let rig = try await started(3)
    rig.model.focusMoved(to: .tile("v1"))
    rig.model.downPressed(on: "v3")
    rig.model.focusMoved(to: .button(.watchFromStart))
    let before = rig.model.focusRequest
    await rig.publish(live: 3, ended: ["v2"])
    XCTAssertEqual(rig.tile("v2").phase, .ended)
    XCTAssertEqual(rig.model.focusRequest, before)
  }

  func testThePictureWithTheSoundEndingWhileFocusIsOnRemoveStaysTheOneRemoveTakesOut() async throws {
    let rig = try await started(2)
    rig.model.focusMoved(to: .tile("v1"))
    rig.model.downPressed(on: "v1")
    rig.model.focusMoved(to: .button(.remove))
    await rig.publish(live: 2, ended: ["v1"])
    XCTAssertEqual(rig.model.soundID, "v2")
    XCTAssertEqual(rig.model.controls.title, "Title v1")
    rig.model.performLater(.remove)
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v2"], "Remove took out another picture")
  }

  func testThePictureWithTheSoundEndingWhileFocusIsOnItMovesFocusToTheNewSoundPicture() async throws {
    let rig = try await started(2)
    rig.model.focusMoved(to: .tile("v1"))
    await rig.publish(live: 2, ended: ["v1"])
    XCTAssertEqual(rig.model.soundID, "v2")
    XCTAssertEqual(rig.model.focusRequest?.target, .tile("v2"))
  }

  func testDownOnAPictureThatIsOverGoesToTheButtonThatPlaysItAgain() async throws {
    let rig = try await started(2)
    await rig.publish(live: 2, ended: ["v2"])
    rig.model.focusMoved(to: .tile("v1"))
    rig.model.focusMoved(to: .tile("v2"))
    rig.model.downPressed(on: "v2")
    XCTAssertEqual(rig.model.focusRequest?.target, .button(.playFromStart))

    let recording = MultiviewVideos.video("rec", minutesAgo: 600, live: false)
    let failing = try MultiviewRig(live: MultiviewVideos.live(1), first: recording, test: self)
    failing.start()
    await failing.publish(live: 1)
    failing.fake("rec").fail("bad")
    await settle()
    failing.model.focusMoved(to: .tile("v1"))
    failing.model.focusMoved(to: .tile("rec"))
    failing.model.downPressed(on: "rec")
    XCTAssertEqual(failing.model.focusRequest?.target, .button(.tryAgain))
  }

  func testClosingTheControlsWithFocusInThemSendsFocusBackToThePictureWithTheSound() async throws {
    let rig = try await started(2)
    rig.model.focusMoved(to: .tile("v1"))
    rig.model.downPressed(on: "v2")
    rig.model.focusMoved(to: .row("old1"))
    rig.model.closeControls()
    XCTAssertEqual(rig.model.focusRequest?.target, .tile("v1"))
  }
}
