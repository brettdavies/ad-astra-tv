import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MultiviewPlacesTests: XCTestCase {
  private let recording = MultiviewVideos.video("rec", minutesAgo: 600, live: false)

  private func started(place: Double? = nil) async throws -> MultiviewRig {
    let rig = try MultiviewRig(live: MultiviewVideos.live(1), first: recording, test: self)
    if let place { rig.places.save(place, for: "rec") }
    rig.start()
    rig.fake("rec").duration = 3600
    rig.fake("rec").send(.firstFrame)
    await settle()
    return rig
  }

  func testAFinishedVideoStartsAtItsSavedPlace() async throws {
    let rig = try await started(place: 120)
    XCTAssertEqual(rig.fake("rec").seekTargets, [120])
    XCTAssertTrue(rig.fake("v1").seekTargets.isEmpty)
  }

  func testAFinishedVideoWithNoSavedPlaceStartsAtTheBeginning() async throws {
    let rig = try await started()
    XCTAssertTrue(rig.fake("rec").seekTargets.isEmpty)
  }

  func testAFinishedVideoKeepsItsPlaceAfterTenSecondsAndWhenMultiviewCloses() async throws {
    let rig = try await started()
    rig.fake("rec").position = 90
    await rig.tick(10)
    XCTAssertEqual(rig.places.place(for: "rec"), 90)
    rig.fake("rec").position = 70
    rig.model.close()
    XCTAssertEqual(rig.places.place(for: "rec"), 70)
  }

  func testALiveVideoKeepsNoPlace() async throws {
    let rig = try await started()
    rig.fake("v1").position = 90
    rig.fake("v1").duration = 3600
    await rig.tick(12)
    XCTAssertNil(rig.places.place(for: "v1"))
  }

  func testNothingIsSavedWhileTheTileIsLentAndFiveMinutesPassBeforeItSavesAgainOnReturn() async throws {
    let rig = try await started()
    rig.fake("rec").position = 90
    await rig.tick(10)
    _ = rig.model.enterFullScreen("rec")
    rig.fake("rec").position = 900
    await rig.tick(30)
    XCTAssertEqual(rig.places.place(for: "rec"), 90)
    rig.model.exitFullScreen()
    rig.fake("rec").position = 1000
    await rig.tick(120)
    XCTAssertEqual(rig.places.place(for: "rec"), 90)
    await rig.tick(190)
    XCTAssertEqual(rig.places.place(for: "rec"), 1000)
  }

  func testGoingToTheBackgroundKeepsTheFinishedVideosPlace() async throws {
    let rig = try await started()
    await rig.tick(10)
    rig.fake("rec").position = 93
    rig.model.scenePhaseChanged(.background)
    XCTAssertEqual(rig.places.place(for: "rec"), 93)
  }
}
