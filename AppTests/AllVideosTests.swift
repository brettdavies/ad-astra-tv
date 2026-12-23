import AdAstraCore
@testable import AdAstraTV
import XCTest

final class AllVideosTests: XCTestCase {
  func testTheGalleryRowIsThreeTwentyWideAndTheLargestTextFourTen() {
    XCTAssertEqual(StillRowLayout.gallery.stillWidth(largeText: false), 320)
    XCTAssertEqual(StillRowLayout.gallery.stillWidth(largeText: true), 410)
    XCTAssertEqual(StillRowLayout.gallery.titleLines(largeText: true), 2)
  }

  func testThePanelRowIsTwoSixtyWideWithTwoLinesAndTheLargestTextThreeTwentyFourWithOne() {
    XCTAssertEqual(StillRowLayout.panel.stillWidth(largeText: false), 260)
    XCTAssertEqual(StillRowLayout.panel.titleLines(largeText: false), 2)
    XCTAssertEqual(StillRowLayout.panel.stillWidth(largeText: true), 324)
    XCTAssertEqual(StillRowLayout.panel.titleLines(largeText: true), 1)
  }

  func testThePanelRowTakesNoBackOrPlayPauseOfItsOwnAndShowsNoKind() {
    XCTAssertFalse(StillRowLayout.panel.handlesBack)
    XCTAssertFalse(StillRowLayout.panel.handlesPlayPause)
    XCTAssertFalse(StillRowLayout.panel.showsKind)
    XCTAssertTrue(StillRowLayout.gallery.handlesBack)
    XCTAssertTrue(StillRowLayout.gallery.showsKind)
  }

  func testAStillReadsTheSameInThePanelPlusPlayingForTheOneOnScreen() {
    let video = Video(id: "a", kind: .broadcast, title: "Flight", description: "", date: .now, state: .ended)
    let plain = StillRowItem(video: video, placeSeconds: nil, now: .now, calendar: .current)
    let playing = StillRowItem(video: video, placeSeconds: nil, now: .now, calendar: .current, isPlaying: true)

    XCTAssertEqual(plain.label, "Flight, Broadcast")
    XCTAssertEqual(playing.label, "Flight, Broadcast, playing")
  }
}
