@testable import AdAstraCore
import XCTest

final class TileLayoutStripTests: XCTestCase {
  private let safeArea = TileRect(x: 80, y: 60, width: 1760, height: 960)
  private let strips: [Double] = [30, 34, 40, 46, 52, 58.5, 60, 200]

  private func frames(_ count: Int, strip: Double = TileLayout.titleHeight) -> [TileFrame] {
    TileLayout.frames(forPictures: count, strip: strip)
  }

  func testTheDefaultStripGivesTheDesignedFramesAndSmallerOnesDoNotChangeThem() {
    for count in 1 ... 4 {
      XCTAssertEqual(frames(count, strip: 34).map(\.picture), TileLayout.frames(forPictures: count).map(\.picture))
      XCTAssertEqual(frames(count, strip: 30).map(\.picture), frames(count, strip: 34).map(\.picture))
    }
    XCTAssertEqual(frames(4, strip: 34).map(\.picture.height), [405, 405, 405, 405])
    XCTAssertEqual(frames(4, strip: 34).map(\.picture.y), [68, 68, 569, 569])
  }

  func testEveryFrameWithItsOutlineAndTitleStaysInsideTheSafeAreaAtEveryStrip() {
    for count in 1 ... 4 {
      for strip in strips {
        for frame in frames(count, strip: strip) {
          XCTAssertTrue(safeArea.contains(frame.bounds), "\(count) pictures at strip \(strip): \(frame.bounds)")
        }
      }
    }
  }

  func testEveryPictureStaysSixteenByNineWithinAPoint() {
    for count in 1 ... 4 {
      for strip in strips {
        for frame in frames(count, strip: strip) {
          let wide = frame.picture.width / 16 * 9
          XCTAssertEqual(frame.picture.height, wide, accuracy: 1, "\(count) at \(strip)")
        }
      }
    }
  }

  func testNoFrameTouchesAnother() {
    for count in 2 ... 4 {
      for strip in strips {
        let all = frames(count, strip: strip)
        for (index, first) in all.enumerated() {
          for second in all[(index + 1)...] {
            XCTAssertFalse(first.bounds.intersects(second.bounds), "\(count) at \(strip)")
          }
        }
      }
    }
  }

  func testTheStripIsHeldAtTheLargestTextSize() {
    XCTAssertEqual(frames(4, strip: 200), frames(4, strip: TileLayout.maxStrip))
    XCTAssertEqual(frames(4, strip: 200).first?.strip, TileLayout.maxStrip)
  }

  func testTwoAndThreeKeepTheirPicturesWhileTheirStripsGrow() {
    XCTAssertEqual(frames(2, strip: 58.5).map(\.picture.width), [852, 852])
    XCTAssertEqual(frames(3, strip: 58.5).map(\.picture.width), [1184, 520, 520])
    XCTAssertEqual(frames(3, strip: 58.5).map(\.title.height), [58.5, 58.5, 58.5])
  }

  func testFourShrinksALittleAsTheStripGrows() {
    let largest = frames(4, strip: 58.5)
    XCTAssertEqual(largest[0].picture.height, 368.25, accuracy: 0.01)
    XCTAssertLessThan(largest[0].picture.width, 720)
    XCTAssertGreaterThan(largest[0].picture.width, 600)
    XCTAssertEqual(frames(4, strip: 46)[0].picture.height, 461 - 46 - (44 + 12) / 2, accuracy: 0.01)
  }

  func testFourStaysCenteredWithFortyBetweenTheColumns() {
    for strip in strips {
      let all = frames(4, strip: strip)
      XCTAssertEqual(all[1].picture.x - all[0].picture.maxX, 40, accuracy: 0.01)
      XCTAssertEqual(all[0].picture.x + all[1].picture.maxX, 1920, accuracy: 0.01)
    }
  }

  func testTheMoreLineKeepsToItsPlaceAtTheDefaultStrip() {
    XCTAssertEqual(TileLayout.moreLine(forPictures: 4), TileRect(x: 510, y: 522, width: 900, height: 32))
    XCTAssertEqual(TileLayout.moreLine(forPictures: 2), TileRect(x: 510, y: 944, width: 900, height: 32))
    XCTAssertEqual(TileLayout.moreLine(forPictures: 3), TileRect(x: 510, y: 944, width: 900, height: 32))
  }

  func testTheMoreLineStaysInsideTheSafeAreaAndOffEveryPictureAndTitle() {
    for count in 1 ... 4 {
      for strip in strips {
        let line = TileLayout.moreLine(forPictures: count, strip: strip)
        XCTAssertTrue(safeArea.contains(line), "\(count) at \(strip): \(line)")
        for frame in frames(count, strip: strip) {
          XCTAssertFalse(frame.bounds.intersects(line), "\(count) at \(strip) meets \(frame.bounds)")
        }
      }
    }
  }

  func testTheLiftedPicturesEndAboveTheControlsAndStartAt68() {
    for count in 1 ... 4 {
      for strip in strips {
        let lifted = TileLayout.lifted(frames(max(count, 2), strip: strip))
        let group = lifted.map(\.picture).dropFirst().reduce(lifted[0].picture) { $0.union($1) }
        XCTAssertEqual(group.minY, 68, accuracy: 0.01, "\(count) at \(strip)")
        XCTAssertLessThanOrEqual(group.maxY, 570.01, "\(count) at \(strip)")
        XCTAssertEqual(group.x + group.maxX, 1920, accuracy: 0.01)
        XCTAssertTrue(safeArea.contains(group.outset(by: 8)))
      }
    }
  }

  func testLiftingNeverEnlargesAndKeepsSixteenByNine() {
    for count in 2 ... 4 {
      let original = frames(count)
      for (before, after) in zip(original, TileLayout.lifted(original)) {
        XCTAssertLessThanOrEqual(after.picture.width, before.picture.width + 0.01)
        XCTAssertEqual(after.picture.height, after.picture.width / 16 * 9, accuracy: 1)
      }
    }
  }

  func testLiftingMatchesTheDesignedSlide() {
    let two = TileLayout.lifted(frames(2))
    XCTAssertEqual(two[0].picture, TileRect(x: 88, y: 68, width: 852, height: 479))
    let three = TileLayout.lifted(frames(3))
    XCTAssertEqual(three[0].picture.width / 1184, 0.75, accuracy: 0.01)
    let four = TileLayout.lifted(frames(4))
    XCTAssertEqual(four[0].picture.width / 720, 0.554, accuracy: 0.005)
    XCTAssertEqual(four[2].picture.y, 30.3 + 0.554 * 569, accuracy: 1)
  }

  func testALiftedOutlineKeepsItsThickness() {
    for frame in TileLayout.lifted(frames(4)) {
      XCTAssertEqual(frame.outline.width - frame.picture.width, 16, accuracy: 0.001)
      XCTAssertEqual(frame.outline.height - frame.picture.height, 16, accuracy: 0.001)
    }
  }

  func testOnlyThePicturesWithNothingBelowThemOpenTheControlsOnDown() {
    XCTAssertTrue(TileLayout.isBottom(0, ofPictures: 1))
    XCTAssertEqual((0 ..< 2).map { TileLayout.isBottom($0, ofPictures: 2) }, [true, true])
    XCTAssertEqual((0 ..< 3).map { TileLayout.isBottom($0, ofPictures: 3) }, [true, false, true])
    XCTAssertEqual((0 ..< 4).map { TileLayout.isBottom($0, ofPictures: 4) }, [false, false, true, true])
    XCTAssertFalse(TileLayout.isBottom(4, ofPictures: 4))
    XCTAssertFalse(TileLayout.isBottom(-1, ofPictures: 2))
  }

  func testAPictureUnder700WideGivesItsWholeTitleLineToTheLabel() {
    XCTAssertTrue(TileLayout.isNarrow(520))
    XCTAssertTrue(TileLayout.isNarrow(699.9))
    XCTAssertFalse(TileLayout.isNarrow(700))
    XCTAssertFalse(TileLayout.isNarrow(frames(4)[0].picture.width))
    XCTAssertTrue(TileLayout.isNarrow(frames(3)[1].picture.width))
    XCTAssertTrue(TileLayout.isNarrow(frames(4, strip: 58.5)[0].picture.width))
  }
}
