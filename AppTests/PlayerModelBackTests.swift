import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import AVKit
import Observation
import SwiftUI
import UIKit
import XCTest

@MainActor
final class PlayerModelBackTests: XCTestCase {
  func testBackWithContextualActionsEmptiesThemAndTheNextBackLeaves() throws {
    let fixture = try PlayerFixture.make(test: self)
    ProbeFeature.offer.contextualActions = [action("Watch Live")]
    fixture.startAndAttach()
    XCTAssertEqual(fixture.surface.contextualActions.count, 1)

    fixture.model.backPressed()
    XCTAssertTrue(fixture.surface.contextualActions.isEmpty)
    XCTAssertEqual(fixture.feature.count { if case .actionsDismissed = $0 { true } else { false } }, 1)
    XCTAssertFalse(fixture.player.isClosed)
    XCTAssertEqual(fixture.requests.leaves, 0)

    fixture.model.backPressed()
    XCTAssertEqual(fixture.requests.leaves, 1)
    XCTAssertEqual(fixture.model.leaveRequests, 1)
  }

  func testBackTakesTheActionsAwayAtOnceSoFocusLeavesThem() throws {
    let fixture = try PlayerFixture.make(test: self)
    ProbeFeature.offer.contextualActions = [action("Watch Live")]
    fixture.startAndAttach()
    let before = fixture.surface.assignments.contextual

    fixture.model.backPressed()
    XCTAssertEqual(fixture.surface.assignments.contextual, before + 1)
    XCTAssertEqual(fixture.surface.contextualAnimated.last, false, "the offer was removed with animations on")
    XCTAssertEqual(fixture.requests.leaves, 0)
  }

  func testBackWithNothingShowingLeaves() throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    fixture.model.backPressed()
    XCTAssertEqual(fixture.requests.leaves, 1)
    XCTAssertEqual(fixture.feature.count { if case .actionsDismissed = $0 { true } else { false } }, 0)
  }

  func testABackThatMissesTheVisibleBarIsUsedUp() throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    fixture.model.transportBar(visible: true)
    fixture.model.backPressed()
    XCTAssertEqual(fixture.requests.leaves, 0)
  }

  func testTheTransportBarSignalFiresOnlyOnChange() throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    let count = { fixture.feature.count { if case .transportBar = $0 { true } else { false } } }
    fixture.model.transportBar(visible: false)
    XCTAssertEqual(count(), 0)
    fixture.model.transportBar(visible: true)
    fixture.model.transportBar(visible: true)
    XCTAssertEqual(count(), 1)
    XCTAssertTrue(fixture.model.transportBarVisible)
    fixture.model.transportBar(visible: false)
    fixture.model.transportBar(visible: false)
    XCTAssertEqual(count(), 2)
  }

  func testTheSystemPlayerOwnsBackOnlyWhileItsBarShowsAndNoCoverIsUp() async throws {
    let fixture = try PlayerFixture.make(test: self)
    ProbeFeature.offer.cover = AnyView(Text("cover"))
    fixture.model.start()
    XCTAssertFalse(fixture.model.playerHandlesBack)
    fixture.model.transportBar(visible: true)
    XCTAssertFalse(fixture.model.playerHandlesBack, "a cover is up")
    XCTAssertFalse(fixture.model.transportBarVisible, "a callback marked the bar as showing under a cover")
    ProbeFeature.offer.cover = nil
    await fixture.tick()
    XCTAssertTrue(fixture.model.playerHandlesBack, "the bar the system reported was forgotten when the cover went")
    fixture.model.transportBar(visible: false)
    XCTAssertFalse(fixture.model.playerHandlesBack)
    fixture.model.transportBar(visible: true)
    XCTAssertTrue(fixture.model.playerHandlesBack)
  }

  func testBackWithACoverGoesStraightToTheCoverEvenWithActionsPending() async throws {
    let fixture = try PlayerFixture.make(test: self)
    ProbeFeature.offer.contextualActions = [action("Watch Live")]
    fixture.startAndAttach()
    ProbeFeature.offer.cover = AnyView(Text("cover"))
    await fixture.tick()

    fixture.model.backPressed()
    XCTAssertEqual(fixture.requests.leaves, 1, "Back did not reach the cover")
    XCTAssertEqual(fixture.feature.count { if case .actionsDismissed = $0 { true } else { false } }, 0)
    XCTAssertEqual(fixture.surface.contextualActions.count, 1, "Back dismissed the actions hidden behind the cover")
  }

  func testACoverHidesTheBarOnlyWhileItIsUpAndAnUnrepeatedCallbackIsNotLost() async throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    fixture.model.transportBar(visible: true)
    XCTAssertTrue(fixture.model.playerHandlesBack)

    ProbeFeature.offer.cover = AnyView(Text("cover"))
    await fixture.tick()
    XCTAssertFalse(fixture.model.transportBarVisible, "the cover hides the bar")
    ProbeFeature.offer.cover = nil
    await fixture.tick()
    XCTAssertTrue(fixture.model.playerHandlesBack, "a cover that came and went forgot the bar the system showed")
    let bar = fixture.feature.signals.compactMap { signal -> Bool? in
      if case let .transportBar(visible) = signal { visible } else { nil }
    }
    XCTAssertEqual(bar, [true, false, true])

    fixture.model.transportBar(visible: false)
    ProbeFeature.offer.cover = AnyView(Text("cover"))
    await fixture.tick()
    fixture.model.transportBar(visible: true)
    XCTAssertFalse(fixture.model.transportBarVisible, "a callback during a cover marked the bar as showing")
    ProbeFeature.offer.cover = nil
    await fixture.tick()
    XCTAssertTrue(fixture.model.playerHandlesBack, "a callback during a cover was not kept for when it went away")
  }

  func testABarTheAppTookAwayIsNotTakenForShowingOnceItMayShowAgain() async throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    fixture.model.transportBar(visible: true)
    ProbeFeature.offer.hidesBar = true
    await fixture.tick()
    ProbeFeature.offer.hidesBar = false
    await fixture.tick()
    XCTAssertFalse(fixture.model.playerHandlesBack, "Back is left to a bar that is not there")
  }

  func testWhatAFeatureOffersWhenTheBarIsHiddenForACoverIsNotOverwritten() async throws {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    fixture.model.transportBar(visible: true)
    ProbeFeature.onBarHidden = { ProbeFeature.offer.overlay = AnyView(Text("after the bar went")) }

    ProbeFeature.offer.cover = AnyView(Text("cover"))
    await fixture.tick()
    XCTAssertNotNil(fixture.model.cover)
    XCTAssertNotNil(fixture.model.overlay, "the overlay a feature offered in answer to the bar going was overwritten")
  }
}
