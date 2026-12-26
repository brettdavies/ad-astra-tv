@testable import AdAstraCore
import XCTest

final class ControlRulesTogetherTests: XCTestCase {
  private func buttons(
    _ together: TogetherControls, picture: SoundPicture = .recording, at index: Int = 0, of count: Int = 2
  ) -> [ControlButton] {
    ControlRules.buttons(for: picture, at: index, of: count, together: together)
  }

  func testTheButtonComesBeforeTheRest() {
    XCTAssertEqual(buttons(.offered), [.launchTogether, .playFromStart, .remove])
    XCTAssertEqual(
      buttons(.offered, at: 1, of: 3),
      [.launchTogether, .playFromStart, .makeLarge, .remove]
    )
  }

  func testWhileOnTheButtonsAreTheModesOwnAndNoOthers() {
    XCTAssertEqual(buttons(.on(hasNextMoment: true)), [.liftoff, .nextMoment, .remove])
    XCTAssertEqual(
      buttons(.on(hasNextMoment: true), at: 2, of: 3),
      [.liftoff, .nextMoment, .makeLarge, .remove]
    )
    XCTAssertEqual(buttons(.on(hasNextMoment: true), at: 0, of: 3), [.liftoff, .nextMoment, .remove])
  }

  func testNextMomentIsLeftOutWhenNoneIsLeft() {
    XCTAssertEqual(buttons(.on(hasNextMoment: false)), [.liftoff, .remove])
  }

  func testWhileOnNoPictureOffersItsOwnButtons() {
    for picture in [SoundPicture.live, .behind, .reconnecting, .ended(canPlayFromStart: true), .cannotPlay, .addressClosed] {
      XCTAssertEqual(buttons(.on(hasNextMoment: true), picture: picture), [.liftoff, .nextMoment, .remove], "\(picture)")
    }
  }

  func testAPressOnAPictureWhileOnFocusesWhatActsOnItOrTheRow() {
    XCTAssertEqual(ControlRules.targetAfterPress(on: buttons(.on(hasNextMoment: true), at: 2, of: 3)), .button(.makeLarge))
    XCTAssertEqual(ControlRules.targetAfterPress(on: buttons(.on(hasNextMoment: true))), .row)
  }
}
