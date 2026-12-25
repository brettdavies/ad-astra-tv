@testable import AdAstraCore
import XCTest

final class TogetherClockTests: XCTestCase {
  private func box(_ count: Int, strip: Double = TileLayout.titleHeight) -> TileRect {
    TogetherRules.clockFrame(forPictures: count, strip: strip, mode: .launch)
  }

  func testTheClockSitsBelowTheTitlesInTwoCentredOnTheScreen() {
    let frame = box(2)
    XCTAssertEqual(frame.x + frame.width / 2, 960, accuracy: 0.5)
    XCTAssertEqual(frame.y, 840, accuracy: 1)
  }

  func testTheClockSitsUnderTheLargePictureInThree() {
    let frame = box(3)
    XCTAssertEqual(frame.x + frame.width / 2, 680, accuracy: 0.5)
    XCTAssertEqual(frame.y, 920, accuracy: 1)
  }

  func testTheClockSitsBetweenTheTopTitlesInFour() {
    let frame = box(4)
    XCTAssertEqual(frame.x + frame.width / 2, 960, accuracy: 0.5)
    XCTAssertEqual(frame.y, 478, accuracy: 1.5)
  }

  func testTheClockFollowsThePicturesWhenTheTitleStripGrows() {
    let normal = box(4)
    let large = box(4, strip: 60)
    let frames = TileLayout.frames(forPictures: 4, strip: 60)
    XCTAssertGreaterThan(large.y, normal.y - 100)
    XCTAssertEqual(large.y + large.height / 2, frames[0].title.y + frames[0].strip / 2, accuracy: 1)
  }

  func testNoClockFitsOnOnePictureAndItStaysWhereTwoPutsIt() {
    XCTAssertEqual(box(1), box(2))
  }

  func testOnlyFourNarrowsItsTitlesTheUpperRowBesideTheClockAndTheLowerRowForTheHintAndTheClock() {
    let upper = [TitleInsets(leading: 0, trailing: 80), TitleInsets(leading: 80, trailing: 0)]
    let lower = [TitleInsets(leading: 0, trailing: 170), TitleInsets(leading: 170, trailing: 0)]
    XCTAssertEqual((0 ... 3).map { TogetherRules.titleInsets(forPicture: $0, ofPictures: 4, mode: .launch) }, upper + lower)
    for count in 1 ... 3 {
      for index in 0 ..< count {
        XCTAssertEqual(TogetherRules.titleInsets(forPicture: index, ofPictures: count, mode: .launch), TitleInsets(leading: 0, trailing: 0))
      }
    }
  }

  func testWithNoClockFourLeavesNothingAboveAnd100BelowOnTheInnerSide() {
    let none = TitleInsets(leading: 0, trailing: 0)
    let expected = [none, none, TitleInsets(leading: 0, trailing: 100), TitleInsets(leading: 100, trailing: 0)]
    XCTAssertEqual((0 ... 3).map { TogetherRules.titleInsets(forPicture: $0, ofPictures: 4, mode: nil) }, expected)
    for count in 1 ... 3 {
      for index in 0 ..< count {
        XCTAssertEqual(TogetherRules.titleInsets(forPicture: index, ofPictures: count, mode: nil), none)
      }
    }
  }

  func testWithALandingClockTheUpperRowKeeps170AndTheLowerRowIs170InBothModes() {
    for mode in [TogetherMode.land(.booster), .land(.ship)] {
      let rows = (0 ... 3).map { TogetherRules.titleInsets(forPicture: $0, ofPictures: 4, mode: mode) }
      XCTAssertEqual(rows.map(\.leading), [0, 170, 0, 170])
      XCTAssertEqual(rows.map(\.trailing), [170, 0, 170, 0])
    }
  }
}
