import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MultiviewHintStateTests: XCTestCase {
  private func started(_ count: Int = 2) async throws -> MultiviewRig {
    let rig = try MultiviewRig(live: MultiviewVideos.live(count), test: self)
    rig.start()
    rig.show()
    await settle()
    return rig
  }

  func testTheHintShowsAtFirstFadesAfterEightSecondsAndComesBackOnAPress() async throws {
    let rig = try await started()
    XCTAssertTrue(rig.model.showsHint)

    await rig.advance(7.9)
    XCTAssertTrue(rig.model.showsHint)
    await rig.advance(0.2)
    XCTAssertFalse(rig.model.showsHint, "the hint stayed after eight seconds alone")

    rig.model.viewerActed()
    XCTAssertTrue(rig.model.showsHint, "a press did not bring the hint back")
  }

  func testTheHintIsNotThereWhileTheControlsAreOpenAndReturnsWhenTheyClose() async throws {
    let rig = try await started()
    rig.model.downPressed(on: "v2")
    XCTAssertFalse(rig.model.showsHint)
    XCTAssertTrue(rig.model.closeControlsOnBack())
    XCTAssertTrue(rig.model.showsHint)
  }

  func testTheHintIsNotThereWhileTheLiveLineShowsEvenWithFourPictures() async throws {
    let rig = try await started(4)
    XCTAssertTrue(rig.model.showsHint)
    rig.model.liveLine = LiveLine(videoID: "v5", title: "Title v5", canAdd: false)
    XCTAssertFalse(rig.model.showsHint)
    rig.model.liveLine = nil
    XCTAssertTrue(rig.model.showsHint)
  }

  func testTheHintStaysWithVoiceOver() async throws {
    let rig = try await started()
    rig.holdsTimers = true
    await rig.advance(60)
    XCTAssertTrue(rig.model.showsHint, "the hint faded where the titles stay")
  }

  func testWithTwoPicturesBothSayToPressDownUntilTheControlsOpen() async throws {
    let rig = try await started()
    XCTAssertEqual(["v1", "v2"].map(rig.model.opensControlsOnDown), [true, true])

    rig.model.downPressed(on: "v2")

    XCTAssertEqual(["v1", "v2"].map(rig.model.opensControlsOnDown), [false, false], "they still said it with the controls open")
  }

  func testWithFourPicturesOnlyTheLowerRowSaysToPressDown() async throws {
    let rig = try await started(4)
    XCTAssertEqual(["v1", "v2", "v3", "v4"].map(rig.model.opensControlsOnDown), [false, false, true, true])
    let drawn = ["v1", "v2", "v3", "v4"].map { id in
      rig.model.focusMoved(to: .tile(id))
      return rig.model.showsControlsHint
    }
    XCTAssertEqual(drawn, [false, false, true, true], "the drawn label and the spoken one differ")
  }
}
