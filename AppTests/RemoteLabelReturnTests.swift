import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import UIKit
import XCTest

@MainActor
private final class StubLender: PlayerLender {
  func playerSwapped(from old: any PlayerControlling, to new: any PlayerControlling) {}
}

@MainActor
final class RemoteLabelReturnTests: XCTestCase {
  private var announced: [String] = []
  private let lender = StubLender()

  override func setUp() async throws {
    MultiviewReturnLabel.announce = { [weak self] words in
      if let self { announced.append(words) }
    }
    MultiviewReturnLabel.holdsTimers = { false }
    addTeardownBlock { @MainActor in
      MultiviewReturnLabel.announce = { Announcer.post($0) }
      MultiviewReturnLabel.holdsTimers = { AssistiveState.shared.holdsTimers }
    }
  }

  private func fixture(
    fromMultiview: Bool = true, playing: Bool = true, settled: Bool = true, also: [any PlayerFeature.Type] = []
  ) async throws -> PlayerFixture {
    let player = FakePlayer()
    player.state = playing ? .playing : .paused
    var options = WatchOptions()
    options.isOverSplit = fromMultiview
    let fixture = try PlayerFixture.make(
      video: .live, options: options, player: player, featureTypes: [ProbeFeature.self] + also + [MultiviewReturnLabel.self], test: self
    )
    fixture.startAndAttach()
    if settled { await fixture.tick() }
    return fixture
  }

  private func isShown(_ fixture: PlayerFixture) throws -> Bool {
    try XCTUnwrap(fixture.model.feature(MultiviewReturnLabel.self)).state.isVisible
  }

  private func offer() -> UIAction { UIAction(title: "Watch Live") { _ in } }

  func testItShowsFromTheFirstPictureForEightSecondsInViewThenHides() async throws {
    let fixture = try await fixture()
    XCTAssertTrue(try isShown(fixture))
    await fixture.tick(7)
    XCTAssertTrue(try isShown(fixture), "it left before the eighth second")
    await fixture.tick()
    XCTAssertFalse(try isShown(fixture), "it stayed past the eighth second")
  }

  func testItWaitsForTheFirstPictureWhenThePlayerHasNoneYet() async throws {
    let fixture = try await fixture(playing: false)
    await fixture.tick(3)
    XCTAssertFalse(try isShown(fixture))
    fixture.player.send(.firstFrame)
    let arrived = await waitUntil { fixture.feature.count { if case .playback(.firstFrame) = $0 { true } else { false } } > 0 }
    XCTAssertTrue(arrived, "the first picture never reached the features")
    await fixture.tick(2)
    XCTAssertTrue(try isShown(fixture))
  }

  func testItWaitsForApplesBarWhenItComesWithTheFirstPictureAndShowsOnceTheBarHasGone() async throws {
    let fixture = try await fixture(settled: false)
    XCTAssertFalse(try isShown(fixture), "it showed before the bar had a chance to")
    fixture.model.transportBar(visible: true)
    await fixture.tick(3)
    XCTAssertFalse(try isShown(fixture))
    fixture.model.transportBar(visible: false)
    XCTAssertTrue(try isShown(fixture), "it did not show once the bar had gone")
  }

  func testItShowsAfterASecondWithAPictureAndNoBar() async throws {
    let fixture = try await fixture(settled: false)
    XCTAssertFalse(try isShown(fixture))
    await fixture.tick()
    XCTAssertTrue(try isShown(fixture), "no bar came and the label stayed away")
  }

  func testItIsHiddenWhileTheBarOrPanelIsUpAndShowsForAnotherEightSecondsWhenItLeaves() async throws {
    let fixture = try await fixture()
    await fixture.tick(5)
    fixture.model.transportBar(visible: true)
    XCTAssertFalse(try isShown(fixture), "it stayed with the bar up")
    XCTAssertTrue(fixture.model.playerHandlesBack, "Back should belong to the bar, which closes first")
    await fixture.tick(20)
    XCTAssertFalse(try isShown(fixture))
    XCTAssertEqual(fixture.requests.leaves, 0)

    fixture.model.transportBar(visible: false)
    XCTAssertTrue(try isShown(fixture), "it did not come back when the bar left")
    await fixture.tick(7)
    XCTAssertTrue(try isShown(fixture), "the bar leaving did not give a fresh eight seconds")
    await fixture.tick()
    XCTAssertFalse(try isShown(fixture))
  }

  func testItIsHiddenDuringAShortVersionFadeToBlackWithoutCountingItsSecondsAndComesBackAfter() async throws {
    let fixture = try await fixture(also: [ShortVersion.self])
    let fade = try XCTUnwrap(fixture.model.feature(ShortVersion.self)).state
    await fixture.tick(4)
    XCTAssertTrue(try isShown(fixture))
    fade.black(true)
    XCTAssertFalse(try isShown(fixture), "it stayed over the fade to black")
    await fixture.tick(20)
    fade.black(false)
    XCTAssertTrue(try isShown(fixture), "it did not come back, or the fade used up its seconds")
    await fixture.tick(3)
    XCTAssertTrue(try isShown(fixture), "the fade took seconds from the eight")
    await fixture.tick()
    XCTAssertFalse(try isShown(fixture))
  }

  func testItIsHiddenWhileAnOfferShowsAndBackRemovesTheOfferFirstThenTheLabelCountsOnFromWhereItWas() async throws {
    let fixture = try await fixture()
    await fixture.tick(3)
    ProbeFeature.offer.contextualActions = [offer()]
    await fixture.tick()
    XCTAssertFalse(try isShown(fixture), "it stayed with an offer showing")
    await fixture.tick(10)

    fixture.model.backPressed()
    XCTAssertEqual(fixture.requests.leaves, 0, "Back left with an offer showing")
    XCTAssertTrue(try isShown(fixture), "it did not come back with the offer")
    await fixture.tick(3)
    XCTAssertTrue(try isShown(fixture))
    await fixture.tick()
    XCTAssertFalse(try isShown(fixture), "the seconds with the offer up counted")
  }

  func testItIsHiddenWhileTheReconnectingCoverIsUp() async throws {
    let fixture = try await fixture()
    ProbeFeature.offer.cover = AnyView(Text("Reconnecting"))
    await fixture.tick()
    XCTAssertNotNil(fixture.model.cover)
    XCTAssertFalse(try isShown(fixture), "it stayed under the cover")
    ProbeFeature.offer.cover = nil
    await fixture.tick()
    XCTAssertTrue(try isShown(fixture))
  }

  func testWithVoiceOverOrSwitchControlItNeverTimesOut() async throws {
    MultiviewReturnLabel.holdsTimers = { true }
    let fixture = try await fixture()
    await fixture.tick(24)
    XCTAssertTrue(try isShown(fixture))
    fixture.model.transportBar(visible: true)
    XCTAssertFalse(try isShown(fixture), "the bar did not hide it")
  }

  func testItSaysBackOnceOnEntryAndNotAgainWhenTheLabelComesBack() async throws {
    let fixture = try await fixture()
    XCTAssertEqual(announced, [ControlRules.pressBackForMultiview])
    fixture.model.transportBar(visible: true)
    fixture.model.transportBar(visible: false)
    await fixture.tick(8)
    XCTAssertEqual(announced.count, 1)
  }

  func testAVideoOpenedOverTheSplitAndAPictureLentByItBothShowItButAGalleryVideoNeverDoes() async throws {
    let over = try await fixture(fromMultiview: true)
    XCTAssertTrue(try isShown(over))

    let player = FakePlayer()
    player.state = .playing
    let lent = try PlayerFixture.make(
      video: .live, lender: lender, player: player, featureTypes: [MultiviewReturnLabel.self], test: self
    )
    lent.startAndAttach()
    await lent.tick()
    XCTAssertTrue(try isShown(lent))

    announced = []
    let gallery = try await fixture(fromMultiview: false)
    await gallery.tick()
    XCTAssertFalse(try isShown(gallery))
    XCTAssertNil(try XCTUnwrap(gallery.model.feature(MultiviewReturnLabel.self)).chrome.overlay)
    XCTAssertEqual(announced, [], "a Gallery video said Back goes to Multiview")
  }
}
