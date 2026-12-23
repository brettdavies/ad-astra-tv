import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MomentsTests: XCTestCase {
  private let landing = MomentsData.event("Booster Landing", at: 389, kind: "land-catch", confirmed: true)
  private let unconfirmed = MomentsData.event("Booster Landing", at: 389, kind: "land-catch")
  private let maxQ = MomentsData.event("Max Q", at: 58)

  func testNoLaunchFileMeansNoTab() async throws {
    let rig = try MomentsRig.make(test: self)
    rig.playPastLaunch()
    rig.serveCatalog()
    await rig.startCatalog()
    rig.startAndAttach(at: 100)
    await rig.tick(8)
    XCTAssertTrue(rig.fixture.surface.customInfoViewControllers.isEmpty)
    XCTAssertEqual(rig.fixture.surface.assignments.tabs, 0)
  }

  func testALaunchFileArrivingLateAddsTheTabOnceAndLaterReadsLeaveItAlone() async throws {
    let rig = try MomentsRig.make(test: self)
    rig.playPastLaunch()
    rig.serveCatalog()
    await rig.startCatalog()
    rig.startAndAttach(at: 100)
    await rig.tick(2)
    XCTAssertNil(rig.tab)

    rig.serveLaunch(MomentsData.launch(now: rig.now, liftoff: rig.liftoff))
    await rig.tick(6)
    await rig.waitForFile()
    await rig.tick()
    let tab = try XCTUnwrap(rig.tab)
    XCTAssertEqual(rig.fixture.surface.assignments.tabs, 1)
    XCTAssertEqual(tab.title, "Moments")

    rig.serveLaunch(MomentsData.launch(now: rig.now, liftoff: rig.liftoff, events: [maxQ]))
    await rig.tick(12)
    XCTAssertTrue(rig.cards.contains("event-other-58"), "the later file did not arrive")
    XCTAssertEqual(rig.fixture.surface.assignments.tabs, 1, "a later read reassigned the tabs")
    XCTAssertTrue(rig.tab === tab)
  }

  func testACatalogThatIsNotReadyWhenThePanelIsMadeStillGivesItsFile() async throws {
    let rig = try MomentsRig.make(test: self)
    rig.playPastLaunch()
    rig.serveCatalog()
    rig.serveLaunch(MomentsData.launch(now: rig.now, liftoff: rig.liftoff))
    rig.startAndAttach(at: 100)
    await rig.tick(2)
    XCTAssertTrue(rig.fetcher.requests.allSatisfy { $0 != rig.location.resolve(MomentsData.address) })
    await rig.startCatalog()
    await rig.tick()
    await rig.waitForFile()
    await rig.tick()
    XCTAssertEqual(rig.cards, ["start", "liftoff"])
  }

  func testAVideoWithNoAddressInTheCatalogGetsNoTabAndNoRequest() async throws {
    let rig = try MomentsRig.make(test: self)
    rig.playPastLaunch()
    rig.serveCatalog(launchURL: nil)
    await rig.startCatalog()
    rig.startAndAttach(at: 100)
    await rig.tick(3)
    XCTAssertNil(rig.tab)
    XCTAssertTrue(rig.fetcher.requests.allSatisfy { $0 != rig.location.resolve(MomentsData.address) })
  }

  func testAConfirmedLandingAppearsAtTheNextReadAndARemovedEventDisappears() async throws {
    let rig = try MomentsRig.make(test: self)
    _ = try await rig.openTab(events: [maxQ, unconfirmed])
    XCTAssertEqual(rig.cards, ["start", "liftoff", "event-other-58"])

    rig.serveLaunch(MomentsData.launch(now: rig.now, liftoff: rig.liftoff, events: [maxQ, landing]))
    await rig.tick(6)
    XCTAssertEqual(rig.cards, ["start", "liftoff", "event-other-58", "event-land-catch-389"])

    rig.serveLaunch(MomentsData.launch(now: rig.now, liftoff: rig.liftoff, events: [landing]))
    await rig.tick(6)
    XCTAssertEqual(rig.cards, ["start", "liftoff", "event-land-catch-389"])
  }

  func testAFileThatHasNotLiftedOffGivesNoTab() async throws {
    let rig = try MomentsRig.make(test: self)
    rig.playPastLaunch()
    rig.serveCatalog()
    rig.serveLaunch(MomentsData.launch(now: rig.now, status: "scheduled", planned: rig.now.addingTimeInterval(600)))
    await rig.startCatalog()
    rig.startAndAttach(at: 100)
    await rig.tick()
    await rig.waitForFile()
    await rig.tick(2)
    XCTAssertNil(rig.tab)
  }

  func testAMomentsFileListsItsEntriesAndNeverReadsALaunchFile() async throws {
    let address = try XCTUnwrap(URL(string: "https://catalog.example/v1/videos/sample-3/moments.json"))
    let rig = try MomentsRig.make(video: .listed(momentsURL: address), test: self)
    rig.serve(MomentsData.moments([("Opening", 0), ("Demo", 3725)]), for: address)
    rig.fixture.startAndAttach()
    await rig.tick()
    let loaded = await waitUntil { rig.fixture.services.launches.momentsFile("sample-3") != nil }
    XCTAssertTrue(loaded)
    await rig.tick()
    XCTAssertEqual(rig.cards, ["moment-0", "moment-1"])
    XCTAssertEqual(rig.tab?.rootView.state.moments.map(\.clockText), ["0:00", "1:02:05"])
  }

  func testTheStateMarksTheMomentWatchedAndTheFirstFocus() async throws {
    let rig = try MomentsRig.make(test: self)
    rig.playPastLaunch()
    rig.serveCatalog()
    rig.serveLaunch(MomentsData.launch(now: rig.now, liftoff: rig.liftoff, events: [maxQ]))
    await rig.startCatalog()
    rig.startAndAttach(at: MomentsData.liftoffOffset + 78)
    await rig.tick()
    await rig.waitForFile()
    await rig.tick()
    let state = try XCTUnwrap(rig.tab).rootView.state
    XCTAssertEqual(state.watchingID, "event-other-58")
    XCTAssertEqual(state.focusID, "event-other-58")
  }
}
