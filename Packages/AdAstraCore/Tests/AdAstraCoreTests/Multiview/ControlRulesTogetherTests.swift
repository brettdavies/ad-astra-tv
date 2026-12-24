@testable import AdAstraCore
import XCTest

final class ControlRulesTogetherTests: XCTestCase {
  private func buttons(
    _ together: TogetherControls, picture: SoundPicture = .recording, at index: Int = 0, of count: Int = 2
  ) -> [ControlButton] {
    ControlRules.buttons(for: picture, at: index, of: count, together: together)
  }

  func testTheButtonComesAfterUpToFourAndBeforeTheRest() {
    XCTAssertEqual(buttons(.offered), [.two, .upToFour, .launchTogether, .playFromStart, .remove])
    XCTAssertEqual(
      buttons(.offered, at: 1, of: 3),
      [.two, .upToFour, .launchTogether, .playFromStart, .makeLarge, .remove]
    )
  }

  func testWithoutItBeingOfferedTheButtonsAreAsBefore() {
    XCTAssertEqual(buttons(.unavailable), [.two, .upToFour, .playFromStart, .remove])
    XCTAssertEqual(ControlRules.buttons(for: .recording, at: 0, of: 2), buttons(.unavailable))
  }

  func testWhileOnTheButtonsAreTheFiveAndNoOthers() {
    XCTAssertEqual(buttons(.on(hasNextMoment: true)), [.launchTogether, .liftoff, .nextMoment, .remove])
    XCTAssertEqual(
      buttons(.on(hasNextMoment: true), at: 2, of: 3),
      [.launchTogether, .liftoff, .nextMoment, .makeLarge, .remove]
    )
    XCTAssertEqual(buttons(.on(hasNextMoment: true), at: 0, of: 3), [.launchTogether, .liftoff, .nextMoment, .remove])
  }

  func testNextMomentIsLeftOutWhenNoneIsLeft() {
    XCTAssertEqual(buttons(.on(hasNextMoment: false)), [.launchTogether, .liftoff, .remove])
  }

  func testWhileOnNoPictureOffersItsOwnButtons() {
    for picture in [SoundPicture.live, .behind, .reconnecting, .ended(canPlayFromStart: true), .cannotPlay, .addressClosed] {
      XCTAssertEqual(buttons(.on(hasNextMoment: true), picture: picture), [.launchTogether, .liftoff, .nextMoment, .remove], "\(picture)")
    }
  }

  func testTheNewButtonsReadAndActOnAllPictures() {
    XCTAssertEqual(ControlButton.launchTogether.title, "Launch Together")
    XCTAssertEqual(ControlButton.liftoff.title, "Liftoff")
    XCTAssertEqual(ControlButton.nextMoment.title, "Next Moment")
    for button in [ControlButton.launchTogether, .liftoff, .nextMoment] {
      XCTAssertEqual(button.spoken, button.title)
      XCTAssertFalse(button.actsOnPicture)
    }
  }

  func testAPressOnAPictureWhileOnFocusesWhatActsOnItOrTheRow() {
    XCTAssertEqual(ControlRules.targetAfterPress(on: buttons(.on(hasNextMoment: true), at: 2, of: 3)), .button(.makeLarge))
    XCTAssertEqual(ControlRules.targetAfterPress(on: buttons(.on(hasNextMoment: true))), .row)
  }

  func testTheSelectedButtonIsTheTogetherButtonWhileOnElseTheMode() {
    XCTAssertEqual(ControlRules.selectedButton(ofPictures: 2, together: false), .two)
    XCTAssertEqual(ControlRules.selectedButton(ofPictures: 4, together: false), .upToFour)
    XCTAssertNil(ControlRules.selectedButton(ofPictures: 1, together: false))
    XCTAssertEqual(ControlRules.selectedButton(ofPictures: 2, together: true), .launchTogether)
  }
}
