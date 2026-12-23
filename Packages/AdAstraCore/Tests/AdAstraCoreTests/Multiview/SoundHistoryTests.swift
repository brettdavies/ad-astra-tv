@testable import AdAstraCore
import XCTest

final class SoundHistoryTests: XCTestCase {
  func testNothingHeardHasNoSound() {
    XCTAssertNil(SoundHistory().current)
  }

  func testTheLastOneHeardHasTheSound() {
    var history = SoundHistory()
    history.hear("A")
    history.hear("B")
    XCTAssertEqual(history.current, "B")
  }

  func testWhenTheOneHeardEndsTheLastOneBeforeItHasTheSound() {
    var history = SoundHistory()
    for id in ["A", "B", "C"] { history.hear(id) }
    history.remove("C")
    XCTAssertEqual(history.current, "B")
    history.remove("B")
    XCTAssertEqual(history.current, "A")
    history.remove("A")
    XCTAssertNil(history.current)
  }

  func testHearingOneAgainMovesItToTheFrontOfTheLine() {
    var history = SoundHistory()
    for id in ["A", "B", "A"] { history.hear(id) }
    history.remove("A")
    XCTAssertEqual(history.current, "B")
    history.remove("B")
    XCTAssertNil(history.current)
  }

  func testRemovingOneThatDoesNotHaveTheSoundLeavesItAlone() {
    var history = SoundHistory()
    for id in ["A", "B", "C"] { history.hear(id) }
    history.remove("A")
    XCTAssertEqual(history.current, "C")
    history.remove("C")
    XCTAssertEqual(history.current, "B")
  }

  func testRemovingOneNeverHeardChangesNothing() {
    var history = SoundHistory()
    history.hear("A")
    history.remove("Z")
    XCTAssertEqual(history.current, "A")
  }

  func testTheOneHeardBeforeIsTheNextToTheLast() {
    var history = SoundHistory()
    XCTAssertNil(history.previous)
    history.hear("A")
    XCTAssertNil(history.previous)
    history.hear("B")
    XCTAssertEqual(history.previous, "A")
    history.hear("C")
    history.hear("A")
    XCTAssertEqual(history.previous, "C")
    history.remove("C")
    XCTAssertEqual(history.previous, "B")
  }
}
