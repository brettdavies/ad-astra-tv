@testable import AdAstraCore
import XCTest

final class TogetherClockTests: XCTestCase {
  private func box(_ count: Int, strip: Double = TileLayout.titleHeight) -> TileRect {
    TogetherRules.clockFrame(forPictures: count, strip: strip, mode: .launch, usesTerms: true)
  }

  func testTheClockSitsBelowTheTitlesInTwoCentredOnTheScreen() {
    let frame = box(2)
    XCTAssertEqual(frame.x + frame.width / 2, 960, accuracy: 0.5)
    XCTAssertEqual(frame.y, 840, accuracy: 1)
  }

  func testTheClockSitsBelowTheLargePictureInThreeCentredLikeTheLabels() {
    let frame = box(3)
    XCTAssertEqual(frame.x + frame.width / 2, 960, accuracy: 0.5)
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

  func testWithoutSpaceflightTermsTheClockReadsInWordsAndTakesALandingClocksRoom() {
    let words = [-18, 0, 4.9, 12].map { TogetherRules.clockText($0, mode: .launch, usesTerms: false) }
    XCTAssertEqual(words, ["Liftoff in 0:18", "Liftoff", "Liftoff", "0:12 after liftoff"])
    XCTAssertEqual(
      TogetherRules.clockFrame(forPictures: 4, strip: 34, mode: .launch, usesTerms: false),
      TogetherRules.clockFrame(forPictures: 4, strip: 34, mode: .land(.booster), usesTerms: false)
    )
    XCTAssertEqual(
      TogetherRules.titleInsets(forPicture: 0, ofPictures: 4, mode: .launch, usesTerms: false),
      TitleInsets(leading: 0, trailing: 170)
    )
  }

  func testNoClockFitsOnOnePictureAndItStaysWhereTwoPutsIt() {
    XCTAssertEqual(box(1), box(2))
  }

  func testOnlyFourNarrowsItsTitlesTheUpperRowBesideTheClockAndTheLowerRowForTheHint() {
    let upper = [TitleInsets(leading: 0, trailing: 80), TitleInsets(leading: 80, trailing: 0)]
    let lower = [TitleInsets(leading: 0, trailing: 200), TitleInsets(leading: 200, trailing: 0)]
    XCTAssertEqual((0 ... 3).map { TogetherRules.titleInsets(forPicture: $0, ofPictures: 4, mode: .launch, usesTerms: true) }, upper + lower)
    for count in 1 ... 3 {
      for index in 0 ..< count {
        XCTAssertEqual(TogetherRules.titleInsets(forPicture: index, ofPictures: count, mode: .launch, usesTerms: true), TitleInsets(leading: 0, trailing: 0))
      }
    }
  }

  func testWithNoClockFourLeavesNothingAboveAnd200BelowOnTheInnerSide() {
    let none = TitleInsets(leading: 0, trailing: 0)
    let expected = [none, none, TitleInsets(leading: 0, trailing: 200), TitleInsets(leading: 200, trailing: 0)]
    XCTAssertEqual((0 ... 3).map { TogetherRules.titleInsets(forPicture: $0, ofPictures: 4, mode: nil, usesTerms: true) }, expected)
    XCTAssertEqual((0 ... 3).map { TileLayout.titleEndsAtTheRight($0, ofPictures: 4) }, [false, true, false, true])
    for count in 1 ... 3 {
      for index in 0 ..< count {
        XCTAssertEqual(TogetherRules.titleInsets(forPicture: index, ofPictures: count, mode: nil, usesTerms: true), none)
      }
    }
  }
}
