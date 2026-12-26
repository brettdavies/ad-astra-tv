@testable import AdAstraCore
import XCTest

final class ControlRulesLandingTests: XCTestCase {
  private func buttons(
    _ together: TogetherControls, canLaunch: Bool = false, canLand: Bool = false, picture: SoundPicture = .recording,
    at index: Int = 0, of count: Int = 2
  ) -> [ControlButton] {
    ControlRules.buttons(for: picture, at: index, of: count, together: together, canLaunch: canLaunch, canLand: canLand)
  }

  func testOffTheTwoModesThatFitAreShownInOrder() {
    XCTAssertEqual(buttons(.offered, canLand: true), [.launchTogether, .landTogether, .playFromStart, .remove])
    XCTAssertEqual(buttons(.offered, canLand: false), [.launchTogether, .playFromStart, .remove])
    XCTAssertEqual(buttons(.unavailable, canLand: true), [.playFromStart, .remove])
  }

  func testOnTheModeInUseHasNoButtonAndTheOtherOneShowsOnlyWhenItFits() {
    let launch = TogetherControls.on(hasNextMoment: true, mode: .launch)
    XCTAssertEqual(buttons(launch, canLaunch: true, canLand: true), [.landTogether, .liftoff, .nextMoment, .remove])
    XCTAssertEqual(buttons(launch, canLaunch: true), [.liftoff, .nextMoment, .remove])
    for kind in LandingKind.allCases {
      let land = TogetherControls.on(hasNextMoment: true, mode: .land(kind))
      XCTAssertEqual(buttons(land, canLaunch: true, canLand: true), [.launchTogether, .landing, .nextMoment, .remove])
      XCTAssertEqual(buttons(land, canLand: true), [.landing, .nextMoment, .remove])
    }
  }

  func testOnTheMakeLargeButtonAndNoMomentStayAsTheyWere() {
    let on = TogetherControls.on(hasNextMoment: false, mode: .land(.booster))
    XCTAssertEqual(buttons(on, at: 2, of: 3), [.landing, .makeLarge, .remove])
    XCTAssertEqual(buttons(on, picture: .live), [.landing, .remove])
  }

  func testAPressWhileOnInLandFocusesWhatActsOnThePictureOrTheRow() {
    let on = TogetherControls.on(hasNextMoment: true, mode: .land(.booster))
    XCTAssertEqual(ControlRules.targetAfterPress(on: buttons(on, at: 2, of: 3)), .button(.makeLarge))
    XCTAssertEqual(ControlRules.targetAfterPress(on: buttons(on)), .row)
  }
}
