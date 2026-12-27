import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LaunchTogetherControlsTests: XCTestCase {
  private func started(
    _ shown: [Flight] = [Flights.a, Flights.b], also: [Flight] = [], live: [Video] = []
  ) async throws -> TogetherRig {
    try await TogetherRig.make(showing: shown, also: also, liveInCatalog: live, test: self)
  }

  func testTheButtonIsOfferedWhenEveryPictureIsAFlownLaunch() async throws {
    let rig = try await started()
    rig.model.openControls(.first)
    let buttons = rig.model.controls.buttons
    XCTAssertTrue(buttons.contains(.launchTogether))
    XCTAssertTrue(buttons.contains(.playFromStart), "Play from Start is there while it is off")
  }

  func testALivePictureMeansNoButton() async throws {
    let rig = try await TogetherRig.make(
      showing: [Flights.a, Flights.b], liveTiles: [MultiviewVideos.video("v1", minutesAgo: 1)], test: self
    )
    XCTAssertEqual(rig.model.tiles.count, 3)
    rig.model.openControls(.first)
    XCTAssertFalse(rig.model.controls.buttons.contains(.launchTogether))
    rig.model.perform(.launchTogether)
    XCTAssertFalse(rig.together.isOn)
  }

  func testWhileItIsOnTheControlsAreTheModesOwnButtons() async throws {
    let rig = try await started([Flights.a, Flights.b, Flights.c])
    await rig.turnOn()
    rig.model.moved(to: "b")
    rig.model.openControls(.first)
    XCTAssertEqual(rig.model.controls.buttons, [.liftoff, .nextMoment, .makeLarge, .remove])
  }

  func testPressingLaunchTogetherOrLiftoffClosesTheControls() async throws {
    let rig = try await started()
    for button in [ControlButton.launchTogether, .liftoff] {
      rig.model.openControls(.first)
      XCTAssertTrue(rig.model.controls.isOpen)
      await rig.perform(button)
      XCTAssertFalse(rig.model.controls.isOpen, "\(button.title) left the controls open")
    }
    XCTAssertTrue(rig.together.isOn)
  }

  func testNextMomentKeepsTheControlsOpenAndGivesFocusToLiftoffOnceTheLastMomentIsSpent() async throws {
    let rig = try await started()
    await rig.turnOn()
    rig.model.openControls(.first)
    rig.model.focusMoved(to: .button(.nextMoment))
    let before = rig.model.focusRequest
    await rig.perform(.nextMoment)
    XCTAssertTrue(rig.model.controls.isOpen)
    XCTAssertEqual(rig.model.focusRequest, before, "focus was sent away from Next Moment")
    for _ in 0 ..< 10 where rig.model.controls.buttons.contains(.nextMoment) { await rig.perform(.nextMoment) }
    XCTAssertTrue(rig.model.controls.isOpen)
    XCTAssertEqual(rig.model.focusRequest?.target, .button(.liftoff))
  }

  func testRemoveKeepsTheControlsOpenForTheNextAction() async throws {
    let rig = try await started([Flights.a, Flights.b, Flights.c])
    await rig.turnOn()
    rig.model.openControls(.first)
    await rig.perform(.remove)
    XCTAssertTrue(rig.model.controls.isOpen)
    XCTAssertTrue(rig.together.isOn)
    XCTAssertEqual(rig.model.tiles.count, 2)
  }

  func testEachPictureHasItsLaunchFileAndLetsItGoWhenRemovedOrWhenMultiviewCloses() async throws {
    let rig = try await started()
    let launches = rig.model.services.launches
    XCTAssertNotNil(launches.launchFile("launch-a"))
    XCTAssertNotNil(launches.launchFile("launch-b"))
    await rig.perform(.remove)
    XCTAssertNil(launches.launchFile("launch-a"))
    XCTAssertNotNil(launches.launchFile("launch-b"))
    rig.model.close()
    XCTAssertNil(launches.launchFile("launch-b"))
  }

  func testTheRowListsOnlyFlownLaunchesWhileItIsOnAndReadsTheirFilesUntilTheControlsClose() async throws {
    let live = MultiviewVideos.video("v9", minutesAgo: 1)
    let rig = try await started(also: [Flights.c, Flights.d], live: [live])
    let launches = rig.model.services.launches
    rig.model.openControls(.first)
    XCTAssertTrue(rig.model.controls.row.contains { $0.id == "v9" }, "the row should list a live video while it is off")
    rig.model.closeControls()
    await rig.turnOn()
    rig.model.openControls(.first)
    await settle()
    await rig.rig.tick(1)
    XCTAssertEqual(rig.model.controls.row.map(\.id), ["d", "c"])
    XCTAssertNotNil(launches.launchFile("launch-c"))
    XCTAssertNotNil(launches.launchFile("launch-d"))
    rig.model.closeControls()
    await settle()
    XCTAssertNil(launches.launchFile("launch-c"))
    XCTAssertNil(launches.launchFile("launch-d"))
    XCTAssertNotNil(launches.launchFile("launch-a"))
  }

  func testTheClockIsHiddenBeforeItIsOnAndAfterOnlyOnePictureIsLeft() async throws {
    let rig = try await started()
    XCTAssertFalse(rig.together.readout.isVisible)
    await rig.turnOn()
    await rig.play(5)
    XCTAssertTrue(rig.together.readout.isVisible)
    XCTAssertEqual(rig.together.readout.text, "Liftoff in 0:25")
    await rig.perform(.remove)
    XCTAssertFalse(rig.together.readout.isVisible)
  }

  func testAMomentNameShowsForTwentySecondsOnThePictureWhoseFileHasIt() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(30 + 58)
    XCTAssertEqual(rig.together.readout.names["a"], "Max Q")
    XCTAssertEqual(rig.together.readout.names["b"], "Max Q")
    await rig.play(19)
    XCTAssertEqual(rig.together.readout.names["a"], "Max Q")
    await rig.play(2)
    XCTAssertNil(rig.together.readout.names["a"])
  }
}
