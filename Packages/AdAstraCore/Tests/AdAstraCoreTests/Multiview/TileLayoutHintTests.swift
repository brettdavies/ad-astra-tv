@testable import AdAstraCore
import XCTest

final class TileLayoutHintTests: XCTestCase {
  private let strips: [Double] = [34, 47, 60]
  private let canvas = TileRect(x: 0, y: 0, width: 1920, height: 1080)

  private func narrowedTitles(_ count: Int, strip: Double, mode: TogetherMode?) -> [TileRect] {
    TileLayout.frames(forPictures: count, strip: strip).enumerated().map { index, frame in
      let insets = TogetherRules.titleInsets(forPicture: index, ofPictures: count, mode: mode)
      let title = frame.title
      return TileRect(
        x: title.x + insets.leading, y: title.y, width: title.width - insets.leading - insets.trailing, height: title.height
      )
    }
  }

  private func clock(_ count: Int, strip: Double, mode: TogetherMode?) -> TileRect? {
    mode.map { TogetherRules.clockFrame(forPictures: count, strip: strip, mode: $0) }
  }

  func testAtNormalSizeTheLineStartsAt984ForEveryCount() {
    for count in 2 ... 4 {
      XCTAssertEqual(TileLayout.hint(forPictures: count).y, 984, "\(count)")
    }
  }

  func testFourSitsBetweenTheLowerTitlesInTheirOwnLineWithRoomFor240Or380() {
    for strip in strips {
      let frames = TileLayout.frames(forPictures: 4, strip: strip)
      for (clockOn, width) in [(false, 240.0), (true, 380.0)] {
        let place = TileLayout.hint(forPictures: 4, strip: strip, clockOn: clockOn)
        XCTAssertEqual(place.y, frames[2].title.y, "strip \(strip)")
        XCTAssertEqual(place.height, strip)
        XCTAssertEqual(place.width, width, "strip \(strip), clock \(clockOn)")
        XCTAssertEqual(place.x + place.width / 2, 960, accuracy: 1e-9)
      }
    }
  }

  func testTwoThreeAndFourTouchNoTitleClockOrOtherLineAtThreeTextSizes() {
    let modes: [TogetherMode?] = [nil, .launch, .land(.booster)]
    for count in 2 ... 4 {
      for strip in strips {
        for mode in modes {
          for moreLine in [false, true] where moreLine ? mode == nil && count >= 3 : true {
            let line = moreLine ? TileLayout.moreLine(forPictures: count, strip: strip) : nil
            let clock = clock(count, strip: strip, mode: mode)
            let avoid = [line, clock].compactMap(\.self)
            let place = TileLayout.hint(forPictures: count, strip: strip, clockOn: mode != nil, avoiding: avoid)
            let label = "\(count) pictures, strip \(strip), mode \(String(describing: mode)), more line \(moreLine)"
            let others =
              TileLayout.frames(forPictures: count, strip: strip).map(\.outline)
                + narrowedTitles(count, strip: strip, mode: mode) + avoid
            for other in others { XCTAssertFalse(place.intersects(other), "\(label) touches \(other)") }
            XCTAssertTrue(canvas.contains(place), "\(label) leaves the screen: \(place)")
          }
        }
      }
    }
  }

  func testAMoreLineBelowThreePicturesPushesTheHintSixUnderItOnlyWhenItWouldTouch() {
    let normal = TileLayout.moreLine(forPictures: 3, strip: 34)
    XCTAssertEqual(TileLayout.hint(forPictures: 3, strip: 34, avoiding: [normal]).y, 984, "it would not touch at 34")
    let large = TileLayout.moreLine(forPictures: 3, strip: 60)
    let moved = TileLayout.hint(forPictures: 3, strip: 60, avoiding: [large])
    XCTAssertEqual(moved.y, large.maxY + 6)
  }
}
