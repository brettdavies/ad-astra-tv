@testable import AdAstraCore
import XCTest

final class LiveEdgeTests: XCTestCase {
  func testNothingBehindWithoutASeekableRange() {
    XCTAssertNil(LiveEdge.secondsBehind(position: 100, seekable: nil))
  }

  func testSecondsBehindIsTheDistanceToTheEnd() {
    XCTAssertEqual(LiveEdge.secondsBehind(position: 700, seekable: 0 ... 720), 20)
  }

  func testAPositionPastTheEndIsNotBehind() {
    XCTAssertEqual(LiveEdge.secondsBehind(position: 725, seekable: 0 ... 720), 0)
  }

  func testFifteenSecondsOrLessIsAtLive() {
    XCTAssertNil(LiveEdge.label(secondsBehind: 0))
    XCTAssertNil(LiveEdge.label(secondsBehind: 15))
    XCTAssertNil(LiveEdge.label(secondsBehind: nil))
  }

  func testBetweenFifteenSecondsAndAMinuteSaysLessThanAMinute() {
    XCTAssertEqual(LiveEdge.label(secondsBehind: 15.5), "Less than a minute behind")
    XCTAssertEqual(LiveEdge.label(secondsBehind: 59.9), "Less than a minute behind")
  }

  func testAMinuteOrMoreCountsWholeMinutes() {
    XCTAssertEqual(LiveEdge.label(secondsBehind: 60), "1 min behind")
    XCTAssertEqual(LiveEdge.label(secondsBehind: 119.9), "1 min behind")
    XCTAssertEqual(LiveEdge.label(secondsBehind: 12 * 60 + 5), "12 min behind")
  }

  func testAnHourOrMoreIsWordedAsLengthsAre() {
    XCTAssertEqual(LiveEdge.label(secondsBehind: 3599), "59 min behind")
    XCTAssertEqual(LiveEdge.label(secondsBehind: 7259), "2 h behind")
    XCTAssertEqual(LiveEdge.label(secondsBehind: 69 * 60), "1 h 9 min behind")
  }

  func testNonNumbersAreNotBehind() {
    XCTAssertNil(LiveEdge.label(secondsBehind: .nan))
    XCTAssertNil(LiveEdge.label(secondsBehind: .infinity))
    XCTAssertNil(LiveEdge.secondsBehind(position: .nan, seekable: 0 ... 720))
  }
}
