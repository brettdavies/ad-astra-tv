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

  func testFourStaysCenteredWithFortyBetweenTheColumns() {
    for strip in strips {
      let all = frames(4, strip: strip)
      XCTAssertEqual(all[1].picture.x - all[0].picture.maxX, 40, accuracy: 0.01)
      XCTAssertEqual(all[0].picture.x + all[1].picture.maxX, 1920, accuracy: 0.01)
    }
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
        XCTAssertLessThanOrEqual(group.maxY, TileLayout.controlsTop(strip: strip) - 25.9, "\(count) at \(strip)")
        XCTAssertEqual(group.x + group.maxX, 1920, accuracy: 0.01)
        XCTAssertTrue(safeArea.contains(group.outset(by: 8)))
      }
    }
  }

  func testTheLiftedTitlesStayAboveTheControlsAndOffTheOtherPictures() {
    for count in 2 ... 4 {
      for strip in [34, TileLayout.largeHintStrip] {
        let lifted = TileLayout.lifted(frames(count, strip: strip))
        for frame in lifted {
          XCTAssertLessThanOrEqual(frame.title.maxY, TileLayout.controlsTop(strip: strip), "\(count) at \(strip)")
          XCTAssertFalse(lifted.contains { $0.outline.intersects(frame.title) }, "\(count) at \(strip)")
        }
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
    XCTAssertEqual(two[0].picture.y, 68)
    XCTAssertEqual(two[0].picture.width, 770.2, accuracy: 0.1)
    let three = TileLayout.lifted(frames(3))
    XCTAssertEqual(three[0].picture.width / 1184, 0.650, accuracy: 0.005)
    let four = TileLayout.lifted(frames(4))
    XCTAssertEqual(four[0].picture.width / 720, 0.467, accuracy: 0.005)
    XCTAssertEqual(four[2].picture.y, 46.2 + 0.467 * 569, accuracy: 1)
  }

  func testOnlyThePicturesWithNothingBelowThemOpenTheControlsOnDown() {
    XCTAssertTrue(TileLayout.isBottom(0, ofPictures: 1))
    XCTAssertEqual((0 ..< 2).map { TileLayout.isBottom($0, ofPictures: 2) }, [true, true])
    XCTAssertEqual((0 ..< 3).map { TileLayout.isBottom($0, ofPictures: 3) }, [true, false, true])
    XCTAssertEqual((0 ..< 4).map { TileLayout.isBottom($0, ofPictures: 4) }, [false, false, true, true])
    XCTAssertFalse(TileLayout.isBottom(4, ofPictures: 4))
    XCTAssertFalse(TileLayout.isBottom(-1, ofPictures: 2))
  }
}
