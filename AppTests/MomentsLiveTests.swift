import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MomentsLiveTests: XCTestCase {
  private let landing = MomentsData.event("Booster Landing", at: 389, kind: "land-catch", confirmed: true)
  private let shipCatch = MomentsData.event("Ship Catch", at: 500, kind: "land-catch")
  private let deploy = MomentsData.event("Payload Deploy", at: 720)

  private let lostShip = MomentsData.event("Ship Catch", at: 500, kind: "land-catch", outcome: "lost")

  private func openLive(
    behind: Double, dated: Bool = true, events: [[String: Any]]? = nil, terms: Bool = false
  ) async throws -> MomentsRig {
    let rig = try MomentsRig.make(video: .flown(live: true), test: self)
    rig.fixture.services.preferences.spaceflightTerms = terms
    let player = rig.fixture.player
    let edge = rig.start
    player.seekableRange = 120 ... 1620
    if dated { player.dateOrigin = edge.addingTimeInterval(-1620) }
    rig.serveCatalog()
    rig.serveLaunch(MomentsData.launch(
      now: rig.now, liftoff: rig.start.addingTimeInterval(-600), events: events ?? [landing, shipCatch, deploy]
    ))
    await rig.startCatalog()
    rig.startAndAttach(at: 1620 - behind)
    await rig.tick()
    await rig.waitForFile()
    await rig.tick()
    return rig
  }

  func testAtTheLiveEdgeOnlyWhatHasHappenedIsListedAndAnUnconfirmedLandingNeverIs() async throws {
    let rig = try await openLive(behind: 0)
    XCTAssertEqual(rig.cards, ["start", "liftoff", "event-land-catch-389"])
  }

  func testAViewerBehindLiveStillSeesEverythingUpToTheLiveEdge() async throws {
    let rig = try await openLive(behind: 300)
    XCTAssertEqual(rig.cards, ["start", "liftoff", "event-land-catch-389"])
  }

  func testALiveVideoWithNoDateYetShowsNoTabAndGainsOneWhenTheDateArrives() async throws {
    let rig = try await openLive(behind: 0, dated: false)
    XCTAssertNil(rig.tab)
    rig.fixture.player.dateOrigin = rig.start.addingTimeInterval(-1620)
    await rig.tick()
    XCTAssertEqual(rig.cards, ["start", "liftoff", "event-land-catch-389"])
    XCTAssertEqual(rig.fixture.surface.assignments.tabs, 1)
  }

  func testALostDateForOneReadKeepsTheTabAndDoesNotReassignIt() async throws {
    let rig = try await openLive(behind: 0)
    let tab = try XCTUnwrap(rig.tab)
    let origin = try XCTUnwrap(rig.fixture.player.dateOrigin)
    rig.fixture.player.dateOrigin = nil
    await rig.tick(2)
    XCTAssertTrue(rig.tab === tab)
    XCTAssertEqual(rig.cards.count, 3)
    rig.fixture.player.dateOrigin = origin
    await rig.tick()
    XCTAssertEqual(rig.fixture.surface.assignments.tabs, 1)
  }

  func testAnOutcomeIsHiddenFiveMinutesBehindShowsOnceReachedAndStaysAfterAJumpBack() async throws {
    let rig = try await openLive(behind: 300, events: [landing, lostShip])
    let confirmedOnly = ["start", "liftoff", "event-land-catch-389"]
    XCTAssertEqual(rig.cards, confirmedOnly)
    rig.fixture.player.position = 1620 - 90
    await rig.tick()
    XCTAssertEqual(rig.cards, confirmedOnly + ["event-land-catch-500"])
    rig.fixture.player.position = 1620 - 300
    await rig.tick(3)
    XCTAssertEqual(rig.cards, confirmedOnly + ["event-land-catch-500"])
  }

  func testAnOutcomeStaysHiddenWhileTheViewerIsOnTheLiveEdgeBeforeItsTime() async throws {
    let rig = try await openLive(behind: 0, events: [landing, MomentsData.event("Ship Catch", at: 700, kind: "land-catch", outcome: "lost")])
    XCTAssertEqual(rig.cards, ["start", "liftoff", "event-land-catch-389"])
  }

  func testTheTermsNameTheCardsInTheChosenWords() async throws {
    let rig = try await openLive(behind: 0, events: [landing, lostShip], terms: true)
    XCTAssertEqual(rig.tab?.rootView.state.moments.map(\.title), ["Start", "Liftoff", "Booster Landing", "Ship RUD"])
  }

  func testStartReadsAsWatchingNearTheLowerEndOfTheSeekableRange() async throws {
    let rig = try await openLive(behind: 0)
    rig.fixture.player.position = 130
    await rig.tick()
    XCTAssertEqual(rig.tab?.rootView.state.watchingID, "start")
  }

  func testTheTabIsTheSameObjectOnEveryRead() async throws {
    let rig = try await openLive(behind: 0)
    let first = try XCTUnwrap(rig.tab)
    await rig.tick(5)
    XCTAssertTrue(rig.tab === first)
    XCTAssertEqual(rig.fixture.surface.assignments.tabs, 1)
  }
}
