@testable import AdAstraCore
import XCTest

final class TileLayoutTests: XCTestCase {
  private func frames(_ count: Int) -> [TileFrame] {
    TileLayout.frames(forPictures: count)
  }

  func testNoPicturesHasNoFramesAndMoreThanFourStaysAtFour() {
    XCTAssertTrue(frames(0).isEmpty)
    XCTAssertEqual(frames(7), frames(4))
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
}
