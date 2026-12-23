import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import Observation
import XCTest

@MainActor
final class MultiviewControlsTimersTests: XCTestCase {
  private func started(_ count: Int = 2) async throws -> MultiviewRig {
    let rig = try MultiviewRig(live: MultiviewVideos.live(count), test: self)
    rig.start()
    rig.show()
    await settle()
    return rig
  }

  func testTheControlsCloseAfterFifteenSecondsWithoutAPressAndFocusGoesBackToThePicture() async throws {
    let rig = try await started()
    rig.model.downPressed(on: "v2")
    await rig.advance(14.9)
    XCTAssertTrue(rig.model.controls.isOpen)
    await rig.advance(0.2)
    XCTAssertFalse(rig.model.controls.isOpen)
    XCTAssertEqual(rig.model.focusRequest?.target, .tile("v1"))
  }

  func testAPressRestartsTheFifteenSeconds() async throws {
    let rig = try await started()
    rig.model.downPressed(on: "v2")
    await rig.advance(10)
    rig.model.viewerActed()
    await rig.advance(10)
    XCTAssertTrue(rig.model.controls.isOpen)
    await rig.advance(5.1)
    XCTAssertFalse(rig.model.controls.isOpen)
  }

  func testWithVoiceOverTheControlsStayOpen() async throws {
    let rig = try await started()
    rig.holdsTimers = true
    rig.model.downPressed(on: "v2")
    await rig.advance(60)
    XCTAssertTrue(rig.model.controls.isOpen)
  }

  func testBackClosesTheControlsFirstAndThenLeaves() async throws {
    let rig = try await started()
    rig.model.downPressed(on: "v2")
    XCTAssertTrue(rig.model.closeControlsOnBack())
    XCTAssertFalse(rig.model.controls.isOpen)
    XCTAssertFalse(rig.model.closeControlsOnBack())
  }

  func testAloneTheControlsNeverCloseAndBackDoesNotCloseThem() async throws {
    let recording = MultiviewVideos.video("rec", minutesAgo: 600, live: false)
    let rig = try MultiviewRig(live: [], first: recording, test: self)
    rig.start()
    await settle()
    XCTAssertTrue(rig.model.controls.isOpen)
    await rig.advance(120)
    XCTAssertTrue(rig.model.controls.isOpen)
    XCTAssertFalse(rig.model.closeControlsOnBack())
  }

  func testTheOnceASecondUpdateNeverChangesWhatTheButtonsRead() async throws {
    let recording = MultiviewVideos.video("rec", minutesAgo: 600, live: false)
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), first: recording, test: self)
    rig.start()
    rig.show()
    rig.fake("rec").duration = 3600
    await settle()
    rig.model.downPressed(on: "v2")
    rig.model.moved(to: "rec")
    let controls = rig.model.controls
    var shelf = 0
    var readout = 0
    withObservationTracking {
      _ = rig.model.controls
      _ = rig.model.focusRequest
      _ = rig.model.liveLine
    } onChange: {
      shelf += 1
    }
    withObservationTracking {
      _ = rig.tile("rec").readout.progress
    } onChange: {
      readout += 1
    }
    for second in 1 ... 5 {
      rig.fake("rec").position = Double(second * 30)
      await rig.tick()
      rig.model.viewerActed()
    }
    XCTAssertEqual(readout, 1, "the position never reached the readout")
    XCTAssertNotNil(rig.tile("rec").readout.progress)
    XCTAssertEqual(shelf, 0, "the once-a-second update rebuilt the buttons")
    XCTAssertEqual(rig.model.controls, controls)
  }

  func testTheOnceASecondUpdateOnALiveVideoDoesNotChangeWhatTheButtonsReadUntilItFallsBehind() async throws {
    let rig = try await started()
    rig.model.downPressed(on: "v2")
    rig.fake("v1").seekableRange = 0 ... 600
    rig.fake("v1").position = 599
    var shelf = 0
    withObservationTracking {
      _ = rig.model.controls
    } onChange: {
      shelf += 1
    }
    for _ in 1 ... 5 {
      await rig.tick()
      rig.model.viewerActed()
    }
    XCTAssertEqual(shelf, 0)
    rig.fake("v1").position = 100
    await rig.tick()
    XCTAssertEqual(shelf, 1)
    XCTAssertTrue(rig.model.controls.buttons.contains(.watchLive))
  }
}
