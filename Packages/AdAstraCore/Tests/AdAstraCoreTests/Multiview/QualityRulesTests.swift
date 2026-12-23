@testable import AdAstraCore
import XCTest

final class QualityRulesTests: XCTestCase {
  private let start = Date(timeIntervalSince1970: 1_800_000_000)

  private func stalls(at offsets: [Double]) -> QualityRules {
    var rules = QualityRules()
    for offset in offsets { rules.recordStall(at: start.addingTimeInterval(offset)) }
    return rules
  }

  func testTheSplitStartsAt1080WithATenSecondBuffer() {
    let rules = QualityRules()
    XCTAssertEqual(rules.maximumHeight, 1080)
    XCTAssertEqual(QualityRules.forwardBuffer, 10)
    XCTAssertFalse(rules.isReduced)
  }

  func testOneStallChangesNothing() {
    XCTAssertEqual(stalls(at: [0]).maximumHeight, 1080)
  }

  func testTwoStallsIn59SecondsDropToSevenTwenty() {
    let rules = stalls(at: [0, 59])
    XCTAssertEqual(rules.maximumHeight, 720)
    XCTAssertTrue(rules.isReduced)
  }

  func testTwoStallsIn61SecondsChangeNothing() {
    XCTAssertEqual(stalls(at: [0, 61]).maximumHeight, 1080)
  }

  func testTwoStallsExactlyAMinuteApartCountAsWithinAMinute() {
    XCTAssertEqual(stalls(at: [0, 60]).maximumHeight, 720)
  }

  func testStallsFarApartNeverAddUpButANearPairLaterStillDoes() {
    XCTAssertEqual(stalls(at: [0, 100, 200]).maximumHeight, 1080)
    XCTAssertEqual(stalls(at: [0, 100, 150]).maximumHeight, 720)
  }

  func testSevenTwentyStaysOnceSet() {
    var rules = stalls(at: [0, 10])
    rules.recordStall(at: start.addingTimeInterval(10000))
    XCTAssertEqual(rules.maximumHeight, 720)
  }

  func testRecordingTheStallThatReducesSaysSoOnce() {
    var rules = QualityRules()
    XCTAssertFalse(rules.recordStall(at: start))
    XCTAssertTrue(rules.recordStall(at: start.addingTimeInterval(5)))
    XCTAssertFalse(rules.recordStall(at: start.addingTimeInterval(6)))
  }
}
