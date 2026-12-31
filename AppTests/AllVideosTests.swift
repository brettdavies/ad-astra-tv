import AdAstraCore
@testable import AdAstraTV
import XCTest

final class AllVideosTests: XCTestCase {
  func testTheGalleryRowIsThreeTwentyWideAndTheLargestTextFourTen() {
    XCTAssertEqual(StillRowLayout.gallery.stillWidth(largeText: false), 320)
    XCTAssertEqual(StillRowLayout.gallery.stillWidth(largeText: true), 410)
    XCTAssertEqual(StillRowLayout.gallery.titleLines(largeText: true), 2)
  }

  @MainActor func testAtTheLargestTextThreeStillsAreWiderAndTwoBesideAListKeepTheirWidth() {
    XCTAssertEqual(AllVideosGrid.cellWidth(for: .accessibility5, columns: 3), 500)
    XCTAssertEqual(AllVideosGrid.cellWidth(for: .accessibility5, columns: 3, isCompact: true), 445)
    XCTAssertEqual(AllVideosGrid.cellWidth(for: .accessibility5, columns: 2), 410)
  }

  func testThePanelRowIsTwoSixtyWideWithTwoLinesAndTheLargestTextThreeTwentyFourWithOne() {
    XCTAssertEqual(StillRowLayout.panel.stillWidth(largeText: false), 260)
    XCTAssertEqual(StillRowLayout.panel.titleLines(largeText: false), 2)
    XCTAssertEqual(StillRowLayout.panel.stillWidth(largeText: true), 324)
    XCTAssertEqual(StillRowLayout.panel.titleLines(largeText: true), 1)
  }

  func testThePanelRowShowsNoKindAndTheGalleryRowDoes() {
    XCTAssertFalse(StillRowLayout.panel.showsCaption)
    XCTAssertTrue(StillRowLayout.gallery.showsCaption)
  }

  private func groups(_ count: Int, live: Int = 0) -> [MonthGroup] {
    let videos = (0 ..< count).map { index in
      Video(
        id: "v\(index)", title: "Flight", description: "",
        date: Date(timeIntervalSince1970: 1_800_000_000 - Double(index) * 3600),
        state: index < live ? .live : .ended, streamURL: URL(string: "https://example.com/a.m3u8")
      )
    }
    return MonthGroups.groups(from: videos, calendar: .current)
  }

  func testAStillBelowTheFirstRowIsBelow() {
    let list = groups(12)
    XCTAssertEqual(StillPlace("v4", in: list, columns: 4), .below)
    XCTAssertEqual(StillPlace("v11", in: list, columns: 4), .below)
    XCTAssertEqual(StillPlace("v3", in: list, columns: 3), .below)
  }

  func testAStillInTheFirstRowIsSoAndAButtonOrNoFocusIsNoStill() {
    let list = groups(12)
    XCTAssertEqual(StillPlace("v0", in: list, columns: 4), .firstRow)
    XCTAssertEqual(StillPlace("v3", in: list, columns: 4), .firstRow)
    XCTAssertEqual(StillPlace("v2", in: list, columns: 3), .firstRow)
    for focused in [nil, "#year", "#rocket"] {
      XCTAssertNil(StillPlace(focused, in: list, columns: 4), focused ?? "none")
    }
  }

  @MainActor func testWithoutTheYearMenuBackFromAFarStillGoesToTheFirstStill() {
    let situation = BrowseSituation("v9", in: groups(12), columns: 4, hasYearMenu: false, isDimmed: false)
    XCTAssertEqual(situation.buttons.back, .app(.climbsToFirstStill))
    XCTAssertNil(StillPlace("v9", in: [], columns: 4))
  }

  @MainActor func testADimmedStillFarDownIsNoStillSoBackLeavesAndATogetherPageKeepsStart() {
    let list = groups(12)
    XCTAssertEqual(BrowseSituation("v9", in: list, columns: 4, hasYearMenu: true, isDimmed: true), .control)
    XCTAssertEqual(TogetherSituation("v9", in: list, columns: 3, hasYearMenu: true, isDimmed: true), .control)
  }

  func testTheFirstRowIsTheFirstGroupsOnlyLiveIncluded() {
    let list = groups(8, live: 2)
    XCTAssertEqual(list.first?.isLive, true)
    XCTAssertEqual(StillPlace("v1", in: list, columns: 4), .firstRow)
    XCTAssertEqual(StillPlace("v2", in: list, columns: 4), .below)
  }

  func testAStillShowsAndSpeaksItsDayAndALiveOneKeepsItsStartedLine() {
    let calendar = Calendar(identifier: .gregorian)
    let date = Date(timeIntervalSince1970: 1_798_000_000)
    let ended = Video(id: "a", title: "Flight", description: "", date: date, state: .ended)
    let live = Video(id: "b", title: "Flight", description: "", date: date, state: .live)
    let day = LaunchDateText.day(date, calendar: calendar)
    func item(_ video: Video, isPlaying: Bool = false) -> StillRowItem {
      StillRowItem(video: video, placeSeconds: nil, now: date, calendar: calendar, isPlaying: isPlaying)
    }

    XCTAssertEqual(item(ended).caption, day)
    XCTAssertEqual(item(ended).label, "Flight, \(day)")
    XCTAssertEqual(item(ended, isPlaying: true).label, "Flight, \(day), playing")
    XCTAssertEqual(item(live).label, "Flight, live now")
    XCTAssertTrue(item(live).caption.hasPrefix("Started "), item(live).caption)
  }

  func testALandingLineTakesTheDaysPlaceOnceInTheLabel() {
    let calendar = Calendar(identifier: .gregorian)
    let date = Date(timeIntervalSince1970: 1_798_000_000)
    let ended = Video(id: "a", title: "Flight", description: "", date: date, state: .ended)
    let landing = StillRowItem.Landing(title: "Booster Catch", words: LaunchWords())
    let item = StillRowItem(video: ended, placeSeconds: nil, now: date, calendar: calendar, landing: landing)
    let day = LaunchDateText.day(date, calendar: calendar)

    XCTAssertEqual(item.caption, "Booster Catch, \(day)")
    XCTAssertEqual(item.label, "Flight, Booster Catch, \(day)")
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
