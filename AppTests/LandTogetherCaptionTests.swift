import AdAstraCore
@testable import AdAstraTV
import XCTest

final class LandTogetherCaptionTests: XCTestCase {
  private let calendar = Calendar(identifier: .gregorian)
  private let video = Video(
    id: "v", kind: .broadcast, title: "Starship Flight 16", description: "",
    date: Date(timeIntervalSince1970: 1_766_340_000), state: .ended, durationSeconds: 3600
  )

  private func item(_ landing: StillRowItem.Landing?, showsDate: Bool = true) -> StillRowItem {
    StillRowItem(
      video: video, placeSeconds: nil, now: video.date.addingTimeInterval(86400), calendar: calendar,
      showsDate: showsDate, chosenPosition: 1, landing: landing
    )
  }

  private var day: String { LaunchDateText.day(video.date, calendar: calendar) }

  func testAStillNamesItsLandingAndItsDay() {
    let named = item(.init(title: "Booster Catch", words: LaunchWords()))
    XCTAssertEqual(named.caption, "Booster Catch, \(day)")
    XCTAssertTrue(named.label.contains("Booster Catch, \(day)"), named.label)
  }

  func testLaunchTogetherStillsKeepTheDayAlone() {
    XCTAssertEqual(item(nil).caption, day)
  }

  func testWithoutADateThereIsNoLandingLine() {
    XCTAssertNotEqual(item(.init(title: "Booster Catch", words: LaunchWords()), showsDate: false).caption, "Booster Catch, \(day)")
  }

  func testSpaceflightTermsChangeTheCaptionAndVoiceOverHearsTheLongForm() {
    let terms = LaunchWords(usesTerms: true, landingSite: .droneShip)
    let named = item(.init(title: "Booster Landing", words: terms))
    XCTAssertEqual(named.caption, "ASDS Landing, \(day)")
    XCTAssertTrue(named.label.contains("drone ship Landing, \(day)"), named.label)
    XCTAssertFalse(named.label.contains("ASDS"), named.label)
  }

  func testTheChosenPlaceStaysAtTheEndOfTheLabel() {
    let named = item(.init(title: "Ship Catch", words: LaunchWords()))
    XCTAssertTrue(named.label.hasSuffix(TogetherWords.chosenLabel(position: 1)), named.label)
  }
}
