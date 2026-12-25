import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MomentsCardTests: XCTestCase {
  private let features: [any PlayerFeature.Type] = [MomentsTab.self, ShortVersion.self]

  private func state(_ rig: MomentsRig) throws -> MomentsState {
    try XCTUnwrap(rig.tab).rootView.state
  }

  private func openPast(events: [[String: Any]]) async throws -> MomentsRig {
    let rig = try MomentsRig.make(features: features, test: self)
    _ = try await rig.openTab(events: events)
    await rig.tick()
    return rig
  }

  private func openLive() async throws -> MomentsRig {
    let rig = try MomentsRig.make(video: .flown(live: true), features: features, test: self)
    let player = rig.fixture.player
    player.seekableRange = 120 ... 1620
    player.duration = nil
    player.dateOrigin = rig.start.addingTimeInterval(-1620)
    rig.serveCatalog()
    rig.serveLaunch(MomentsData.launch(
      now: rig.now, liftoff: rig.start.addingTimeInterval(-600), events: [ShortVersionRig.landing]
    ))
    await rig.startCatalog()
    rig.startAndAttach(at: 1620)
    player.play()
    await rig.tick()
    await rig.waitForFile()
    await rig.tick(2)
    return rig
  }

  func testAPastLaunchOffersTheShortVersionWithItsPartsAndMinutes() async throws {
    let rig = try await openPast(events: [ShortVersionRig.landing, ShortVersionRig.separation])
    let card = try XCTUnwrap(state(rig).card)
    XCTAssertEqual(card.title, "Short Version")
    XCTAssertEqual(card.detail, "3 parts, 2 min")
    XCTAssertEqual(card.spoken, "Short Version, 3 parts, 2 minutes")
    XCTAssertEqual(rig.cards.first, "start")
    XCTAssertFalse(rig.cards.contains(MomentsView.shortVersionID), "the card is a Moment")
  }

  func testOneMinuteIsSpokenInTheSingular() async throws {
    let short: [String: Any] = ["kind": "deploy", "title": "Deploy", "at": 600, "clipBefore": 0, "clipAfter": 5]
    let rig = try await openPast(events: [short])
    let card = try XCTUnwrap(state(rig).card)
    XCTAssertEqual(card.detail, "2 parts, 1 min")
    XCTAssertEqual(card.spoken, "Short Version, 2 parts, 1 minute")
  }

  func testAReelOfOnePartMakesNoCard() async throws {
    let rig = try await openPast(events: [])
    XCTAssertEqual(rig.cards, ["start", "liftoff"])
    XCTAssertNil(try state(rig).card)
  }

  func testTheWatchingCardAndTheFirstFocusAreTheMomentsWhateverTheShortVersionCard() async throws {
    let rig = try await openPast(events: [ShortVersionRig.landing, ShortVersionRig.separation])
    XCTAssertEqual(try state(rig).focusID, "start")
    XCTAssertNil(try state(rig).watchingID)
    rig.fixture.player.position = MomentsData.liftoffOffset + 5
    await rig.tick()
    XCTAssertEqual(try state(rig).focusID, "liftoff")
    XCTAssertEqual(try state(rig).watchingID, "liftoff")
  }

  func testChoosingTheCardClosesThePanelStartsTheReelAndChoosingItAgainStopsIt() async throws {
    let rig = try await openPast(events: [ShortVersionRig.landing, ShortVersionRig.separation])
    let tab = try XCTUnwrap(rig.tab)
    tab.selectShortVersion()
    XCTAssertEqual(rig.fixture.surface.panelCloses, [true])
    XCTAssertEqual(try state(rig).card?.title, "Stop Short Version")
    XCTAssertEqual(try state(rig).card?.spoken, "Stop Short Version, 3 parts, 2 minutes")
    await rig.tick(3)
    XCTAssertEqual(rig.fixture.model.metadata.subtitle, "Short Version, 1 of 3")

    tab.selectShortVersion()
    XCTAssertEqual(rig.fixture.surface.panelCloses, [true, true])
    XCTAssertEqual(try state(rig).card?.title, "Short Version")
    await rig.tick(2)
    XCTAssertNil(rig.fixture.model.metadata.subtitle)
  }

  func testAMomentChosenLeavesThePanelOpen() async throws {
    let rig = try await openPast(events: [ShortVersionRig.landing, ShortVersionRig.separation])
    try XCTUnwrap(rig.tab).select("start")
    await rig.tick()
    XCTAssertEqual(rig.fixture.surface.panelCloses, [])
  }

  func testALiveVideoOffersCatchUpAndStopCatchUp() async throws {
    let rig = try await openLive()
    let card = try XCTUnwrap(state(rig).card)
    XCTAssertEqual(card.title, "Catch Up")
    XCTAssertEqual(card.detail, "2 parts, 2 min")
    try XCTUnwrap(rig.tab).selectShortVersion()
    XCTAssertEqual(try state(rig).card?.title, "Stop Catch Up")
    XCTAssertEqual(try state(rig).card?.spoken, "Stop Catch Up, 2 parts, 2 minutes")
  }
}
