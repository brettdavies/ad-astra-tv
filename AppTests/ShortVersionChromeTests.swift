import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class ShortVersionChromeTests: XCTestCase {
  private var surface: FakeSurface { rig.fixture.surface }
  private var rig: MomentsRig!

  private func openLive(behind: Double) async throws {
    let both = PlayerFeatures.all.filter { $0 == LiveOffer.self || $0 == ShortVersion.self }
    XCTAssertEqual(both.count, 2)
    rig = try MomentsRig.make(video: .flown(live: true), features: both, test: self)
    let player = rig.fixture.player
    player.seekableRange = 0 ... 2000
    player.duration = nil
    player.dateOrigin = rig.start.addingTimeInterval(-1990)
    rig.serveCatalog()
    rig.serveLaunch(MomentsData.launch(
      now: rig.now, liftoff: rig.start.addingTimeInterval(-1500), events: [ShortVersionRig.landing]
    ))
    await rig.startCatalog()
    rig.startAndAttach(at: 1990 - behind)
    player.play()
    await rig.tick(3)
    await rig.waitForFile()
    await rig.tick()
  }

  private func titles() -> [String] { surface.infoViewActions?.map(\.title) ?? [] }

  func testTheFeatureComesBeforeTheLiveOfferSoItsSubtitleIsTheOneThatShows() {
    let names = PlayerFeatures.all.map { String(describing: $0) }
    XCTAssertEqual(names.first, "ShortVersion")
    XCTAssertLessThan(try XCTUnwrap(names.firstIndex(of: "ShortVersion")), try XCTUnwrap(names.firstIndex(of: "LiveOffer")))
  }

  func testCatchUpsSubtitleReplacesTheMinutesBehindAndTheyReturnWhenItEnds() async throws {
    try await openLive(behind: 720)
    XCTAssertEqual(rig.fixture.model.metadata.subtitle, "12 min behind")
    XCTAssertEqual(titles(), ["Watch Live", "Catch Up"])
    try trigger(XCTUnwrap(surface.infoViewActions.first { $0.title == "Catch Up" }))
    await rig.tick(2)
    XCTAssertEqual(rig.fixture.model.metadata.subtitle, "Catch Up, 1 of 2")
    XCTAssertEqual(titles(), ["Watch Live", "Stop Catch Up"])
    XCTAssertTrue(surface.ownsSkips)
    rig.fixture.model.skip(forward: true)
    await rig.tick(2)
    XCTAssertEqual(rig.fixture.model.metadata.subtitle, "Catch Up, 2 of 2")
    try trigger(XCTUnwrap(surface.infoViewActions.first { $0.title == "Stop Catch Up" }))
    await rig.tick()
    XCTAssertTrue(rig.fixture.model.metadata.subtitle?.hasSuffix("min behind") ?? false)
    XCTAssertFalse(surface.ownsSkips)
    XCTAssertEqual(titles(), ["Watch Live", "Catch Up"])
  }

  func testNothingIsReassignedToTheSurfaceOnEveryTick() async throws {
    try await openLive(behind: 720)
    let before = surface.assignments
    await rig.tick(5)
    XCTAssertEqual(surface.assignments.info, before.info)
    XCTAssertEqual(surface.assignments.tabs, before.tabs)
    XCTAssertEqual(surface.assignments.skips, before.skips)
    try trigger(XCTUnwrap(surface.infoViewActions.first { $0.title == "Catch Up" }))
    await rig.tick(2)
    let running = surface.assignments
    await rig.tick(5)
    XCTAssertEqual(surface.assignments.info, running.info)
    XCTAssertEqual(surface.assignments.tabs, running.tabs)
    XCTAssertEqual(surface.assignments.menu, running.menu)
    XCTAssertEqual(surface.assignments.skips, running.skips)
  }

  func testThePanelStillOffersWatchLiveFirstAndStopSecondWhileItRuns() async throws {
    try await openLive(behind: 720)
    try trigger(XCTUnwrap(surface.infoViewActions.first { $0.title == "Catch Up" }))
    await rig.tick(2)
    XCTAssertEqual(titles(), ["Watch Live", "Stop Catch Up"])
    XCTAssertNotNil(rig.fixture.model.overlay)
  }

  func testAPanelOpenedAtTheEdgeStillStartsFromTheBeginningAfterWatchLiveTakesItsPlace() async throws {
    try await openLive(behind: 5)
    XCTAssertEqual(titles(), ["Catch Up", "Watch from Start"])
    let kept = try XCTUnwrap(surface.infoViewActions.first { $0.title == "Watch from Start" })

    rig.fixture.player.position = 1270
    await rig.tick(2)
    XCTAssertEqual(titles(), ["Watch Live", "Catch Up"])

    trigger(kept)
    await rig.tick(2)
    XCTAssertTrue(rig.fixture.player.seekTargets.contains(0), "seeks: \(rig.fixture.player.seekTargets)")
    XCTAssertEqual(surface.panelCloses.count, 1)
  }
}
