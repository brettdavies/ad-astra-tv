@testable import AdAstraCore
import XCTest

final class TileLayoutTests: XCTestCase {
  private let safeArea = TileRect(x: 80, y: 60, width: 1760, height: 960)

  private func frames(_ count: Int) -> [TileFrame] {
    TileLayout.frames(forPictures: count)
  }

  func testTwoHasTheDesignedFrames() {
    XCTAssertEqual(frames(2).map(\.picture), [
      TileRect(x: 88, y: 277, width: 852, height: 479),
      TileRect(x: 980, y: 277, width: 852, height: 479),
    ])
  }

  func testThreeHasOneLargeAndTwoSmallFrames() {
    XCTAssertEqual(frames(3).map(\.picture), [
      TileRect(x: 88, y: 184, width: 1184, height: 666),
      TileRect(x: 1312, y: 184, width: 520, height: 292),
      TileRect(x: 1312, y: 558, width: 520, height: 292),
    ])
  }

  func testFourHasTheDesignedFrames() {
    XCTAssertEqual(frames(4).map(\.picture), [
      TileRect(x: 220, y: 68, width: 720, height: 405),
      TileRect(x: 980, y: 68, width: 720, height: 405),
      TileRect(x: 220, y: 569, width: 720, height: 405),
      TileRect(x: 980, y: 569, width: 720, height: 405),
    ])
  }

  func testOnePictureUsesTheFirstTwoFrameAndLeavesTheSecondEmpty() {
    XCTAssertEqual(frames(1).map(\.picture), [TileRect(x: 88, y: 277, width: 852, height: 479)])
  }

  func testNoPicturesHasNoFramesAndMoreThanFourStaysAtFour() {
    XCTAssertTrue(frames(0).isEmpty)
    XCTAssertEqual(frames(7), frames(4))
  }

  func testEveryFrameWithItsOutlineAndTitleIsInsideTheSafeArea() {
    for count in 1 ... 4 {
      for frame in frames(count) {
        XCTAssertTrue(safeArea.contains(frame.bounds), "\(count) pictures: \(frame)")
      }
    }
  }

  func testEveryPictureIsSixteenByNineWithinAPoint() {
    for count in 1 ... 4 {
      for frame in frames(count) {
        let picture = frame.picture
        XCTAssertEqual(picture.width * 9 / 16, picture.height, accuracy: 1, "\(count) pictures: \(frame)")
      }
    }
  }

  func testTheOutlineSitsThreeOutsideThePictureAndIsFiveThick() {
    let frame = frames(2)[0]
    XCTAssertEqual(TileLayout.outlineGap, 3)
    XCTAssertEqual(TileLayout.outlineWidth, 5)
    XCTAssertEqual(frame.outline, frame.picture.outset(by: 8))
  }

  func testTheTitleSitsTenBelowThePictureAtItsWidthNeverOnIt() {
    for count in 1 ... 4 {
      for frame in frames(count) {
        XCTAssertEqual(frame.title.minY, frame.picture.maxY + 10)
        XCTAssertEqual(frame.title.minX, frame.picture.minX)
        XCTAssertEqual(frame.title.width, frame.picture.width)
        XCTAssertFalse(frame.title.intersects(frame.picture))
      }
    }
  }

  func testNoTileOverlapsAnother() {
    for count in 2 ... 4 {
      let all = frames(count)
      for (index, frame) in all.enumerated() {
        for other in all[(index + 1)...] {
          XCTAssertFalse(frame.bounds.intersects(other.bounds), "\(count) pictures: \(frame) and \(other)")
        }
      }
    }
  }
}
