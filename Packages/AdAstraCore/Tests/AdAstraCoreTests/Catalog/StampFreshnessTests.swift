@testable import AdAstraCore
import XCTest

final class StampFreshnessTests: XCTestCase {
  private let now = ManifestBuilder.date("2026-12-23T20:00:00Z")

  private func fresh(age: Double, within seconds: Double = 30) -> Bool {
    StampFreshness.isFresh(now.addingTimeInterval(-age), within: seconds, now: now)
  }

  func testAStampIsFreshUntilItIsAsOldAsTheLimit() {
    XCTAssertTrue(fresh(age: 0))
    XCTAssertTrue(fresh(age: 29.9))
    XCTAssertFalse(fresh(age: 30))
    XCTAssertFalse(fresh(age: 3600))
  }

  func testAStampUpToThirtySecondsAheadIsFreshAndFurtherAheadIsNot() {
    XCTAssertTrue(fresh(age: -10))
    XCTAssertTrue(fresh(age: -30))
    XCTAssertFalse(fresh(age: -30.1))
    XCTAssertFalse(fresh(age: -86400))
  }

  func testTheAllowanceAheadDoesNotDependOnTheLimit() {
    XCTAssertTrue(fresh(age: -30, within: 600))
    XCTAssertFalse(fresh(age: -31, within: 600))
    XCTAssertFalse(StampFreshness.isFresh(.distantFuture, within: 600, now: now))
  }
}
