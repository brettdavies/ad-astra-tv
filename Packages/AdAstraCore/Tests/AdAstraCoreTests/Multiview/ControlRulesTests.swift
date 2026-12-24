@testable import AdAstraCore
import XCTest

final class ControlRulesTests: XCTestCase {
  private func buttons(_ picture: SoundPicture, at index: Int = 0, of count: Int = 2) -> [ControlButton] {
    ControlRules.buttons(for: picture, at: index, of: count)
  }

  func testTheButtonsComeInTheDesignedOrder() {
    XCTAssertEqual(
      ControlButton.allCases,
      [
        .two, .upToFour, .launchTogether, .landTogether, .liftoff, .landing, .nextMoment, .tryAgain, .watchLive,
        .watchFromStart, .playFromStart, .makeLarge, .remove,
      ]
    )
  }

  func testALivePictureAmongTwoOffersBothModesWatchFromStartAndRemove() {
    XCTAssertEqual(buttons(.live), [.two, .upToFour, .watchFromStart, .remove])
  }

  func testAPictureBehindLiveAlsoOffersWatchLiveBeforeWatchFromStart() {
    XCTAssertEqual(buttons(.behind), [.two, .upToFour, .watchLive, .watchFromStart, .remove])
  }

  func testAPlayingRecordingOffersPlayFromStart() {
    XCTAssertEqual(buttons(.recording), [.two, .upToFour, .playFromStart, .remove])
  }

  func testAnEndedPictureOffersPlayFromStartOnlyWhenTheCatalogHasAnAddressForIt() {
    XCTAssertEqual(buttons(.ended(canPlayFromStart: true)), [.two, .upToFour, .playFromStart, .remove])
    XCTAssertEqual(buttons(.ended(canPlayFromStart: false)), [.two, .upToFour, .remove])
  }

  func testAPictureThatWontPlayOffersOnlyTryAgainAndRemove() {
    XCTAssertEqual(buttons(.cannotPlay), [.two, .upToFour, .tryAgain, .remove])
    XCTAssertEqual(buttons(.addressClosed), [.two, .upToFour, .remove])
    XCTAssertEqual(buttons(.addressClosed, of: 1), [])
  }

  func testAReconnectingPictureOffersNoActionOfItsOwn() {
    XCTAssertEqual(buttons(.reconnecting), [.two, .upToFour, .remove])
  }

  func testMakeLargeIsOfferedOnlyWithThreeShowingAndOnlyOnASmallOne() {
    XCTAssertEqual(buttons(.live, at: 1, of: 3), [.two, .upToFour, .watchFromStart, .makeLarge, .remove])
    XCTAssertEqual(buttons(.live, at: 0, of: 3), [.two, .upToFour, .watchFromStart, .remove])
    XCTAssertFalse(buttons(.live, at: 1, of: 2).contains(.makeLarge))
    XCTAssertFalse(buttons(.live, at: 1, of: 4).contains(.makeLarge))
  }

  func testAloneThereIsNoRemoveAndNeitherMode() {
    XCTAssertEqual(buttons(.live, of: 1), [.watchFromStart])
    XCTAssertEqual(buttons(.behind, of: 1), [.watchLive, .watchFromStart])
    XCTAssertEqual(buttons(.cannotPlay, of: 1), [.tryAgain])
    XCTAssertEqual(buttons(.ended(canPlayFromStart: false), of: 1), [])
  }

  func testTheModeOnScreenFollowsTheCountOfPictures() {
    XCTAssertNil(ControlRules.selectedMode(ofPictures: 1))
    XCTAssertEqual(ControlRules.selectedMode(ofPictures: 2), .two)
    XCTAssertEqual(ControlRules.selectedMode(ofPictures: 3), .upToFour)
    XCTAssertEqual(ControlRules.selectedMode(ofPictures: 4), .upToFour)
  }

  func testTheModeButtonsReadTheirSpokenWords() {
    XCTAssertEqual(ControlButton.two.spoken, "Two videos")
    XCTAssertEqual(ControlButton.upToFour.spoken, "Up to four videos")
    XCTAssertEqual(ControlButton.watchLive.spoken, "Watch Live")
    XCTAssertEqual(ControlButton.two.title, "Two")
    XCTAssertEqual(ControlButton.upToFour.title, "Up to Four")
    XCTAssertEqual(ControlButton.playFromStart.title, "Play from Start")
    XCTAssertEqual(ControlButton.makeLarge.title, "Make Large")
  }

  func testAddingReplacesWithFourShowingOrWhenThePictureWithTheSoundIsOver() {
    XCTAssertTrue(ControlRules.replaces(.live, ofPictures: 4))
    XCTAssertFalse(ControlRules.replaces(.live, ofPictures: 3))
    XCTAssertTrue(ControlRules.replaces(.ended(canPlayFromStart: true), ofPictures: 2))
    XCTAssertTrue(ControlRules.replaces(.cannotPlay, ofPictures: 3))
    XCTAssertTrue(ControlRules.replaces(.addressClosed, ofPictures: 3))
    XCTAssertFalse(ControlRules.replaces(.reconnecting, ofPictures: 2))
  }

  func testTheHeadingNamesWhatIsReplacedOrAsksOrSaysAddVideo() {
    XCTAssertEqual(ControlRules.heading(replacing: nil, asksToAdd: false), "Add Video")
    XCTAssertEqual(ControlRules.heading(replacing: nil, asksToAdd: true), "Add a video")
    XCTAssertEqual(ControlRules.heading(replacing: "Sample Flight 16", asksToAdd: false), "Replace Sample Flight 16")
    XCTAssertEqual(ControlRules.heading(replacing: "Sample Flight 16", asksToAdd: true), "Replace Sample Flight 16")
  }

  func testTheHeadingSaysWhichKindIsOnWhenOnlyOneIs() {
    let broadcastsOnly = VideoFilters(showsBroadcasts: true, showsVideos: false)
    let videosOnly = VideoFilters(showsBroadcasts: false, showsVideos: true)
    let neither = VideoFilters(showsBroadcasts: false, showsVideos: false)
    XCTAssertEqual(ControlRules.heading(replacing: nil, asksToAdd: false, filters: broadcastsOnly), "Add Video, Broadcasts only")
    XCTAssertEqual(ControlRules.heading(replacing: nil, asksToAdd: false, filters: videosOnly), "Add Video, Videos only")
    XCTAssertEqual(ControlRules.heading(replacing: nil, asksToAdd: false, filters: VideoFilters()), "Add Video")
    XCTAssertEqual(ControlRules.heading(replacing: nil, asksToAdd: false, filters: neither), "Add Video")
    XCTAssertEqual(ControlRules.heading(replacing: nil, asksToAdd: true, filters: videosOnly), "Add a video")
    XCTAssertEqual(ControlRules.heading(replacing: "Sample Flight 16", asksToAdd: false, filters: videosOnly), "Replace Sample Flight 16")
  }

  func testAPressLandsOnTheFirstButtonThatActsOnThePicture() {
    XCTAssertEqual(ControlRules.targetAfterPress(on: [.two, .upToFour, .watchFromStart, .remove]), .button(.watchFromStart))
    XCTAssertEqual(
      ControlRules.targetAfterPress(on: [.two, .upToFour, .watchLive, .watchFromStart, .makeLarge, .remove]),
      .button(.watchLive)
    )
    XCTAssertEqual(ControlRules.targetAfterPress(on: [.two, .upToFour, .tryAgain, .remove]), .button(.tryAgain))
    XCTAssertEqual(
      ControlRules.targetAfterPress(on: [.two, .upToFour, .playFromStart, .remove]), .button(.playFromStart)
    )
  }

  func testAPressOnASmallPictureWithNothingElseToDoLandsOnMakeLarge() {
    XCTAssertEqual(ControlRules.targetAfterPress(on: [.two, .upToFour, .makeLarge, .remove]), .button(.makeLarge))
  }

  func testWhenOnlyRemoveAppliesAPressLandsOnTheRow() {
    XCTAssertEqual(ControlRules.targetAfterPress(on: [.two, .upToFour, .remove]), .row)
    XCTAssertEqual(ControlRules.targetAfterPress(on: []), .row)
  }

  func testTheControlsOpenOnTheFirstVideoInTheRowNeverOnRemove() {
    XCTAssertEqual(ControlRules.firstFocus(rowIsEmpty: false, buttons: [.two, .upToFour, .remove]), .row)
    XCTAssertEqual(ControlRules.firstFocus(rowIsEmpty: true, buttons: [.two, .upToFour, .remove]), .button(.two))
  }

  func testWithNothingToAddAndNoButtonThereIsNothingToFocus() {
    XCTAssertNil(ControlRules.firstFocus(rowIsEmpty: true, buttons: []))
    XCTAssertEqual(ControlRules.firstFocus(rowIsEmpty: false, buttons: []), .row)
  }

  func testTheTimesAreTheDesignedOnes() {
    XCTAssertEqual(ControlRules.closeSeconds, 15)
    XCTAssertEqual(ControlRules.firstTimeSeconds, 5)
    XCTAssertEqual(ControlRules.lineSeconds, 15)
    XCTAssertEqual(ControlRules.rowLimit, GalleryRules.rowLimit)
  }

  func testEachModeHasItsButton() {
    XCTAssertEqual(ControlRules.button(for: .two), .two)
    XCTAssertEqual(ControlRules.button(for: .upToFour), .upToFour)
  }
}
