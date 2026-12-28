import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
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

  func testARowOpenedPartWayShowsTheEdgeOfTheCardBeforeTheFirstWholeOne() async throws {
    let events = (1 ... 9).map { ["kind": "other", "title": "Event \($0)", "at": $0 * 100] as [String: Any] }
    let offered = try await state(openPast(events: events))
    let late = MomentsState()
    late.update(moments: offered.moments, watching: nil, focus: offered.moments.last?.id, card: offered.card)
    let view = MomentsView(state: late, choose: { _ in }, chooseShortVersion: {})
    let window = try UIWindow(windowScene: XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene))
    window.rootViewController = UIHostingController(rootView: view.background(.red).ignoresSafeArea())
    window.isHidden = false
    try await Task.sleep(for: .milliseconds(500))
    let format = UIGraphicsImageRendererFormat()
    format.preferredRange = .standard
    let inTheEdge = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1), format: format).image { _ in
      window.drawHierarchy(in: window.bounds.offsetBy(dx: -20, dy: -MomentsLayout.verticalInset - 80), afterScreenUpdates: true)
    }
    let bytes = try XCTUnwrap(inTheEdge.cgImage?.dataProvider?.data as Data?)
    XCTAssertLessThan(bytes.prefix(4).sorted()[2], 150, "no card over the bright page left of the first whole one: \(Array(bytes.prefix(4)))")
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

  func testAMomentClosesThePanelOnceItHasLandedAndAFailedJumpLeavesItOpen() async throws {
    let rig = try await openPast(events: [ShortVersionRig.landing, ShortVersionRig.separation])
    let window = try show(rig.tab)
    defer { window.isHidden = true }
    rig.fixture.player.seeksSucceed = false
    try XCTUnwrap(rig.tab).select("start")
    await rig.tick()
    XCTAssertEqual(rig.fixture.surface.panelCloses, [])
    rig.fixture.player.seeksSucceed = true
    try XCTUnwrap(rig.tab).select("start")
    await rig.tick()
    XCTAssertEqual(rig.fixture.surface.panelCloses, [true])
  }

  func testAMomentThatLandsAfterTheTabHasGoneClosesNothing() async throws {
    let rig = try await openPast(events: [ShortVersionRig.landing, ShortVersionRig.separation])
    let window = try show(rig.tab)
    defer { window.isHidden = true }
    rig.fixture.player.holdsSeeks = true
    try XCTUnwrap(rig.tab).select("start")
    await settle()
    XCTAssertEqual(rig.fixture.player.heldSeekCount, 1)

    window.rootViewController = UIViewController()
    rig.fixture.player.releaseHeldSeeks()
    await rig.tick()

    XCTAssertEqual(rig.fixture.player.position, 0)
    XCTAssertEqual(rig.fixture.surface.panelCloses, [])
  }

  private func show(_ tab: UIViewController?) throws -> UIWindow {
    let window = try UIWindow(windowScene: XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene))
    window.rootViewController = tab
    window.isHidden = false
    return window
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
