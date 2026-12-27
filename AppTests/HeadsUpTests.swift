import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class HeadsUpTests: XCTestCase {
  private var spoken: [String] = []

  override func setUp() async throws {
    spoken = []
    HeadsUpOverlay.announce = { [self] in spoken.append($0) }
  }

  override func tearDown() async throws {
    HeadsUpOverlay.announce = { Announcer.post($0) }
  }

  private func make(live: Bool = true) async throws -> (MomentsRig, HeadsUpOverlay) {
    let rig = try MomentsRig.make(video: .flown(live: live), features: [], test: self)
    rig.fixture.player.seekableRange = 0 ... 1000
    rig.fixture.player.position = 990
    rig.fixture.player.dateOrigin = rig.start.addingTimeInterval(-1000)
    rig.serveCatalog()
    serve(rig, status: "scheduled")
    await rig.startCatalog()
    return (rig, HeadsUpOverlay(context: rig.fixture.model))
  }

  private func serve(_ rig: MomentsRig, status: String, minutesOut: Double = 4) {
    rig.serveLaunch(MomentsData.launch(
      now: rig.now, status: status, planned: rig.now.addingTimeInterval(minutesOut * 60)
    ))
  }

  private func read(_ rig: MomentsRig, _ overlay: HeadsUpOverlay, seconds: Double = 6) async {
    await rig.fixture.time.advance(by: seconds)
    await settle()
    overlay.handle(.tick)
  }

  func testWithSpaceflightTermsOnTheLabelReadsTMinus() async throws {
    let (rig, overlay) = try await make()
    rig.fixture.services.preferences.spaceflightTerms = true
    overlay.handle(.tick)
    await rig.waitForFile()
    overlay.handle(.tick)
    overlay.handle(.transportBar(visible: true))
    XCTAssertEqual(overlay.state.text, "T-4:10")
  }

  func testARecordingNeverGetsAnOverlayOrARequest() async throws {
    let (rig, overlay) = try await make(live: false)
    overlay.handle(.transportBar(visible: true))
    overlay.handle(.tick)
    XCTAssertNil(overlay.chrome.overlay)
    XCTAssertNil(overlay.state.text)
    XCTAssertTrue(rig.fetcher.requests.allSatisfy { $0 != rig.location.resolve(MomentsData.address) })
  }

  func testTheLabelShowsWithTheControlsAndLeavesWithThem() async throws {
    let (rig, overlay) = try await make()
    overlay.handle(.tick)
    await rig.waitForFile()
    overlay.handle(.tick)
    XCTAssertNil(overlay.state.text, "the label showed with the controls hidden")

    overlay.handle(.transportBar(visible: true))
    XCTAssertEqual(overlay.state.text, "Liftoff in 4:10")
    overlay.handle(.transportBar(visible: false))
    XCTAssertNil(overlay.state.text)
  }

  func testTheLabelLeavesWhileAPartsNameShows() async throws {
    let rig = try MomentsRig.make(video: .flown(live: true), features: [ShortVersion.self, HeadsUpOverlay.self], test: self)
    rig.serveCatalog()
    serve(rig, status: "holding")
    await rig.startCatalog()
    rig.startAndAttach(at: 990)
    rig.fixture.player.dateOrigin = rig.start.addingTimeInterval(-1000)
    await rig.tick()
    await rig.waitForFile()
    rig.fixture.model.transportBar(visible: true)
    let overlay = try XCTUnwrap(rig.fixture.model.feature(HeadsUpOverlay.self))
    let part = try XCTUnwrap(rig.fixture.model.feature(ShortVersion.self)).state
    XCTAssertEqual(overlay.state.text, "Countdown on hold")

    part.show(name: "Stage Separation")
    XCTAssertNil(overlay.state.text)
    part.show(name: nil)
    XCTAssertEqual(overlay.state.text, "Countdown on hold")
  }

  func testALiveVideoGetsAnOverlayAndNeverACover() async throws {
    let (_, overlay) = try await make()
    XCTAssertNotNil(overlay.chrome.overlay)
    for _ in 0 ..< 3 { overlay.handle(.tick) }
    XCTAssertNotNil(overlay.chrome.overlay)
    XCTAssertNil(overlay.chrome.cover)
  }

  func testNoDateMeansNoLabel() async throws {
    let (rig, overlay) = try await make()
    rig.fixture.player.dateOrigin = nil
    overlay.handle(.tick)
    await rig.waitForFile()
    overlay.handle(.transportBar(visible: true))
    XCTAssertNil(overlay.state.text)
  }

  func testTheLabelFollowsThePictureAndDropsWhenTheFileGoesStale() async throws {
    let (rig, overlay) = try await make()
    overlay.handle(.tick)
    await rig.waitForFile()
    overlay.handle(.transportBar(visible: true))
    XCTAssertEqual(overlay.state.text, "Liftoff in 4:10")
    rig.fixture.player.position += 60
    overlay.handle(.tick)
    XCTAssertEqual(overlay.state.text, "Liftoff in 3:10")
    await rig.fixture.time.advance(by: 40)
    overlay.handle(.tick)
    XCTAssertNil(overlay.state.text, "a label outlived its file by more than 30 seconds")
  }

  func testAHoldRunningAgainAndCalledOffAreEachAnnouncedOnceWithTheControlsHidden() async throws {
    let (rig, overlay) = try await make()
    overlay.handle(.tick)
    await rig.waitForFile()
    overlay.handle(.tick)
    XCTAssertTrue(spoken.isEmpty, "the status found on opening was announced")

    serve(rig, status: "holding")
    await read(rig, overlay)
    await read(rig, overlay)
    serve(rig, status: "scheduled")
    await read(rig, overlay)
    await read(rig, overlay)
    serve(rig, status: "scrubbed")
    await read(rig, overlay)
    await read(rig, overlay)
    XCTAssertEqual(spoken, [
      "Sample Flight: countdown on hold.", "Sample Flight: countdown running again.",
      "Sample Flight: launch called off.",
    ])
  }

  func testGivingBackTheRequestAtCloseLeavesNoFile() async throws {
    let (rig, overlay) = try await make()
    overlay.handle(.tick)
    await rig.waitForFile()
    overlay.close()
    overlay.close()
    XCTAssertNil(rig.fixture.services.launches.launchFile(MomentsData.launchID))
  }
}
