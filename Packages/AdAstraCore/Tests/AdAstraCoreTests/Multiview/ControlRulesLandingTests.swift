@testable import AdAstraCore
import XCTest

final class ControlRulesLandingTests: XCTestCase {
  private func buttons(
    _ together: TogetherControls, canLand: Bool = false, picture: SoundPicture = .recording, at index: Int = 0, of count: Int = 2
  ) -> [ControlButton] {
    ControlRules.buttons(for: picture, at: index, of: count, together: together, canLand: canLand)
  }

  func testTheTwoNewButtonsReadAndActOnAllPictures() {
    XCTAssertEqual(ControlButton.landTogether.title, "Land Together")
    XCTAssertEqual(ControlButton.landing.title, "Landing")
    for button in [ControlButton.landTogether, .landing] {
      XCTAssertEqual(button.spoken, button.title)
      XCTAssertFalse(button.actsOnPicture)
    }
  }

  func testLandTogetherFollowsLaunchTogetherAndLandingFollowsLiftoff() {
    let order = ControlButton.allCases
    XCTAssertEqual(order.firstIndex(of: .landTogether), order.firstIndex(of: .launchTogether).map { $0 + 1 })
    XCTAssertEqual(order.firstIndex(of: .landing), order.firstIndex(of: .liftoff).map { $0 + 1 })
  }

  func testOffTheTwoModesThatFitAreShownInOrder() {
    XCTAssertEqual(buttons(.offered, canLand: true), [.two, .upToFour, .launchTogether, .landTogether, .playFromStart, .remove])
    XCTAssertEqual(buttons(.offered, canLand: false), [.two, .upToFour, .launchTogether, .playFromStart, .remove])
    XCTAssertEqual(buttons(.unavailable, canLand: true), [.two, .upToFour, .playFromStart, .remove])
  }

  func testOnInLaunchBothModesShowWhenLandingFitsAndLiftoffIsTheAgainButton() {
    let on = TogetherControls.on(hasNextMoment: true, mode: .launch)
    XCTAssertEqual(buttons(on, canLand: true), [.launchTogether, .landTogether, .liftoff, .nextMoment, .remove])
    XCTAssertEqual(buttons(on, canLand: false), [.launchTogether, .liftoff, .nextMoment, .remove])
  }

  func testOnInLandBothModesShowAndLandingIsTheAgainButton() {
    for kind in LandingKind.allCases {
      let on = TogetherControls.on(hasNextMoment: true, mode: .land(kind))
      XCTAssertEqual(buttons(on, canLand: true), [.launchTogether, .landTogether, .landing, .nextMoment, .remove])
      XCTAssertEqual(buttons(on, canLand: false), [.launchTogether, .landTogether, .landing, .nextMoment, .remove])
    }
  }

  func testOnTheMakeLargeButtonAndNoMomentStayAsTheyWere() {
    let on = TogetherControls.on(hasNextMoment: false, mode: .land(.booster))
    XCTAssertEqual(buttons(on, at: 2, of: 3), [.launchTogether, .landTogether, .landing, .makeLarge, .remove])
    XCTAssertEqual(buttons(on, picture: .live), [.launchTogether, .landTogether, .landing, .remove])
  }

  func testTheSelectedButtonIsTheModeInUse() {
    XCTAssertEqual(ControlRules.selectedButton(ofPictures: 2, together: .land(.booster)), .landTogether)
    XCTAssertEqual(ControlRules.selectedButton(ofPictures: 3, together: .land(.ship)), .landTogether)
    XCTAssertEqual(ControlRules.selectedButton(ofPictures: 3, together: .launch), .launchTogether)
  }

  func testAPressWhileOnInLandFocusesWhatActsOnThePictureOrTheRow() {
    let on = TogetherControls.on(hasNextMoment: true, mode: .land(.booster))
    XCTAssertEqual(ControlRules.targetAfterPress(on: buttons(on, at: 2, of: 3)), .button(.makeLarge))
    XCTAssertEqual(ControlRules.targetAfterPress(on: buttons(on)), .row)
  }
}
