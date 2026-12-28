@testable import AdAstraCore
import XCTest

final class ControlRulesTests: XCTestCase {
  private func buttons(_ picture: SoundPicture, at index: Int = 0, of count: Int = 2) -> [ControlButton] {
    ControlRules.buttons(for: picture, at: index, of: count)
  }

  func testALivePictureAmongTwoOffersWatchFromStartAndRemove() {
    XCTAssertEqual(buttons(.live), [.watchFromStart, .remove])
  }

  func testAPictureBehindLiveAlsoOffersWatchLiveBeforeWatchFromStart() {
    XCTAssertEqual(buttons(.behind), [.watchLive, .watchFromStart, .remove])
  }

  func testAPlayingRecordingOffersPlayFromStart() {
    XCTAssertEqual(buttons(.recording), [.playFromStart, .remove])
  }

  func testAnEndedPictureOffersPlayFromStartOnlyWhenTheCatalogHasAnAddressForIt() {
    XCTAssertEqual(buttons(.ended(canPlayFromStart: true)), [.playFromStart, .remove])
    XCTAssertEqual(buttons(.ended(canPlayFromStart: false)), [.remove])
  }

  func testAPictureThatWontPlayOffersOnlyTryAgainAndRemove() {
    XCTAssertEqual(buttons(.cannotPlay), [.tryAgain, .remove])
    XCTAssertEqual(buttons(.addressClosed), [.remove])
    XCTAssertEqual(buttons(.addressClosed, of: 1), [])
  }

  func testAReconnectingPictureOffersNoActionOfItsOwn() {
    XCTAssertEqual(buttons(.reconnecting), [.remove])
  }

  func testMakeLargeIsOfferedOnlyWithThreeShowingAndOnlyOnASmallOne() {
    XCTAssertEqual(buttons(.live, at: 1, of: 3), [.watchFromStart, .makeLarge, .remove])
    XCTAssertEqual(buttons(.live, at: 0, of: 3), [.watchFromStart, .remove])
    XCTAssertFalse(buttons(.live, at: 1, of: 2).contains(.makeLarge))
    XCTAssertFalse(buttons(.live, at: 1, of: 4).contains(.makeLarge))
  }

  func testAloneThereIsNoRemove() {
    XCTAssertEqual(buttons(.live, of: 1), [.watchFromStart])
    XCTAssertEqual(buttons(.behind, of: 1), [.watchLive, .watchFromStart])
    XCTAssertEqual(buttons(.cannotPlay, of: 1), [.tryAgain])
    XCTAssertEqual(buttons(.ended(canPlayFromStart: false), of: 1), [])
  }

  func testAddingReplacesWithFourShowingOrWhenThePictureWithTheSoundIsOver() {
    XCTAssertTrue(ControlRules.replaces(.live, ofPictures: 4))
    XCTAssertFalse(ControlRules.replaces(.live, ofPictures: 3))
    XCTAssertTrue(ControlRules.replaces(.ended(canPlayFromStart: true), ofPictures: 2))
    XCTAssertTrue(ControlRules.replaces(.cannotPlay, ofPictures: 3))
    XCTAssertTrue(ControlRules.replaces(.addressClosed, ofPictures: 3))
    XCTAssertFalse(ControlRules.replaces(.reconnecting, ofPictures: 2))
  }

  func testTheHeadingNamesWhatIsReplacedOrSaysAddVideo() {
    XCTAssertEqual(ControlRules.heading(replacing: nil), "Add Video")
    XCTAssertEqual(ControlRules.heading(replacing: "Sample Flight 16"), "Replace Sample Flight 16")
  }

  func testAPressLandsOnTheFirstButtonThatActsOnThePicture() {
    XCTAssertEqual(
      ControlRules.targetAfterPress(on: [.watchLive, .watchFromStart, .makeLarge, .remove]),
      .button(.watchLive)
    )
    XCTAssertEqual(ControlRules.targetAfterPress(on: [.tryAgain, .remove]), .button(.tryAgain))
    XCTAssertEqual(
      ControlRules.targetAfterPress(on: [.playFromStart, .remove]), .button(.playFromStart)
    )
  }

  func testAPressOnALivePictureSkipsWatchFromStart() {
    XCTAssertEqual(ControlRules.targetAfterPress(on: [.watchFromStart, .makeLarge, .remove]), .button(.makeLarge))
    XCTAssertEqual(ControlRules.targetAfterPress(on: [.launchTogether, .watchFromStart, .remove]), .row)
  }

  func testAPressOnASmallPictureWithNothingElseToDoLandsOnMakeLarge() {
    XCTAssertEqual(ControlRules.targetAfterPress(on: [.makeLarge, .remove]), .button(.makeLarge))
  }

  func testWhenOnlyRemoveAppliesAPressLandsOnTheRow() {
    XCTAssertEqual(ControlRules.targetAfterPress(on: [.remove]), .row)
    XCTAssertEqual(ControlRules.targetAfterPress(on: []), .row)
  }

  func testTheControlsOpenOnTheFirstVideoInTheRowNeverOnRemove() {
    XCTAssertEqual(ControlRules.firstFocus(rowIsEmpty: false, buttons: [.remove]), .row)
    XCTAssertNil(ControlRules.firstFocus(rowIsEmpty: true, buttons: [.remove]))
  }

  func testWithNothingToAddTheControlsNeverOpenOnTheOtherModesButton() {
    for (other, first) in [(ControlButton.landTogether, ControlButton.liftoff), (.launchTogether, .landing)] {
      let on: [ControlButton] = [other, first, .nextMoment, .remove]
      XCTAssertEqual(ControlRules.firstFocus(rowIsEmpty: true, buttons: on), .button(first))
    }
  }

  func testWithNothingToAddAndNoButtonThereIsNothingToFocus() {
    XCTAssertNil(ControlRules.firstFocus(rowIsEmpty: true, buttons: []))
    XCTAssertEqual(ControlRules.firstFocus(rowIsEmpty: false, buttons: []), .row)
  }
}
