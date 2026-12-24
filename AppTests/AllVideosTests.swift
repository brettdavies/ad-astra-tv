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

  private func groups(_ count: Int, live: Int = 0) -> [MonthGroup] {
    let videos = (0 ..< count).map { index in
      Video(
        id: "v\(index)", kind: .broadcast, title: "Flight", description: "",
        date: Date(timeIntervalSince1970: 1_800_000_000 - Double(index) * 3600),
        state: index < live ? .live : .ended, streamURL: URL(string: "https://example.com/a.m3u8")
      )
    }
    return MonthGroups.groups(from: videos, calendar: .current)
  }

  func testBackFromAStillBelowTheFirstRowGoesToTheTop() {
    let list = groups(12)
    XCTAssertEqual(AllVideosBack.destination(focused: "v4", groups: list, columns: 4, hasYearMenu: true), .top)
    XCTAssertEqual(AllVideosBack.destination(focused: "v11", groups: list, columns: 4, hasYearMenu: true), .top)
    XCTAssertEqual(AllVideosBack.destination(focused: "v3", groups: list, columns: 3, hasYearMenu: true), .top)
  }

  func testBackFromAStillInTheFirstRowAnyButtonOrNoFocusLeaves() {
    let list = groups(12)
    for focused in ["v0", "v3", nil, "#year", "#rocket", "filterBroadcasts"] {
      XCTAssertEqual(
        AllVideosBack.destination(focused: focused, groups: list, columns: 4, hasYearMenu: true), .gallery, "\(focused ?? "none")"
      )
    }
    XCTAssertEqual(AllVideosBack.destination(focused: "v2", groups: list, columns: 3, hasYearMenu: true), .gallery)
  }

  func testWithoutTheYearMenuBackFromAFarStillLeaves() {
    XCTAssertEqual(AllVideosBack.destination(focused: "v9", groups: groups(12), columns: 4, hasYearMenu: false), .gallery)
    XCTAssertEqual(AllVideosBack.destination(focused: "v9", groups: [], columns: 4, hasYearMenu: true), .gallery)
  }

  func testTheFirstRowIsTheFirstGroupsOnlyLiveIncluded() {
    let list = groups(8, live: 2)
    XCTAssertEqual(list.first?.isLive, true)
    XCTAssertEqual(AllVideosBack.destination(focused: "v1", groups: list, columns: 4, hasYearMenu: true), .gallery)
    XCTAssertEqual(AllVideosBack.destination(focused: "v2", groups: list, columns: 4, hasYearMenu: true), .top)
  }

  func testAStillShowsAndSpeaksTheDayOnlyWhenAskedAndALiveOneKeepsItsStartedLine() {
    let calendar = Calendar(identifier: .gregorian)
    let date = Date(timeIntervalSince1970: 1_798_000_000)
    let ended = Video(id: "a", kind: .broadcast, title: "Flight", description: "", date: date, state: .ended)
    let live = Video(id: "b", kind: .broadcast, title: "Flight", description: "", date: date, state: .live)
    let plain = StillRowItem(video: ended, placeSeconds: nil, now: date, calendar: calendar)
    let dated = StillRowItem(video: ended, placeSeconds: nil, now: date, calendar: calendar, showsDate: true)
    let liveDated = StillRowItem(video: live, placeSeconds: nil, now: date, calendar: calendar, showsDate: true)
    XCTAssertEqual(plain.caption, "Broadcast")
    XCTAssertEqual(dated.caption, LaunchDateText.day(date, calendar: calendar))
    XCTAssertEqual(dated.label, "\(plain.label), \(LaunchDateText.day(date, calendar: calendar))")
    let playing = StillRowItem(video: ended, placeSeconds: nil, now: date, calendar: calendar, isPlaying: true, showsDate: true)
    XCTAssertEqual(playing.label, "\(dated.label), playing")
    XCTAssertEqual(liveDated.label, StillRowItem(video: live, placeSeconds: nil, now: date, calendar: calendar).label)
    XCTAssertEqual(liveDated.caption, StillRowItem(video: live, placeSeconds: nil, now: date, calendar: calendar).caption)
  }

  func testWithNoFocusTheMenuThatJustClosedIsTheDefaultWhileItIsOnThePage() {
    let shown = [LaunchMenus.rocketID, LaunchMenus.siteID, LaunchMenus.yearID]
    for menu in shown {
      XCTAssertEqual(LaunchMenus.defaultFocus(lastMenu: menu, shown: shown, still: "v1"), menu)
    }
  }

  func testWithNoMenuBeforeTheDefaultIsTheStillAsItWasOnTheFirstVisit() {
    let shown = [LaunchMenus.rocketID, LaunchMenus.siteID]
    XCTAssertEqual(LaunchMenus.defaultFocus(lastMenu: nil, shown: shown, still: "v1"), "v1")
    XCTAssertNil(LaunchMenus.defaultFocus(lastMenu: nil, shown: shown, still: nil))
  }

  func testAMenuThatLeftThePageGivesTheDefaultBackToTheStill() {
    let shown = [LaunchMenus.rocketID]
    XCTAssertEqual(LaunchMenus.defaultFocus(lastMenu: LaunchMenus.yearID, shown: shown, still: "v1"), "v1")
    XCTAssertEqual(LaunchMenus.defaultFocus(lastMenu: LaunchMenus.rocketID, shown: [], still: "v1"), "v1")
    XCTAssertNil(LaunchMenus.defaultFocus(lastMenu: LaunchMenus.rocketID, shown: [], still: nil))
  }
}
