import AdAstraTestSupport
import XCTest

@testable import AdAstraCore

final class CorrectedTimeTests: XCTestCase {
  private let truth = ManifestBuilder.date("2026-12-23T20:00:00Z")

  private func corrected(clockOffBy seconds: Double) -> (CorrectedTime, ManualTime) {
    let manual = ManualTime(now: truth.addingTimeInterval(seconds))
    return (CorrectedTime(base: manual), manual)
  }

  func testAClockFortyFiveSecondsFastIsCorrected() {
    let (time, _) = corrected(clockOffBy: 45)
    time.observe(serverDate: truth)
    XCTAssertEqual(time.now, truth)
    XCTAssertEqual(time.offsetSeconds, -45)
  }

  func testAClockFortyFiveSecondsSlowIsCorrectedAfterBeingFast() {
    let (time, manual) = corrected(clockOffBy: 45)
    time.observe(serverDate: truth)
    manual.set(now: truth.addingTimeInterval(-45))
    time.observe(serverDate: truth)
    XCTAssertEqual(time.now, truth)
  }

  func testACorrectionKeepsTrackAsTimePasses() async {
    let (time, manual) = corrected(clockOffBy: 45)
    time.observe(serverDate: truth)
    await manual.advance(by: 30)
    XCTAssertEqual(time.now, truth.addingTimeInterval(30))
  }

  func testADifferenceUnderTwoSecondsIsIgnored() {
    let (time, _) = corrected(clockOffBy: 1)
    time.observe(serverDate: truth)
    XCTAssertEqual(time.now, truth.addingTimeInterval(1))
    let (edge, _) = corrected(clockOffBy: 1.9)
    edge.observe(serverDate: truth)
    XCTAssertEqual(edge.offsetSeconds, 0)
    let (limit, _) = corrected(clockOffBy: 2)
    limit.observe(serverDate: truth)
    XCTAssertEqual(limit.offsetSeconds, -2)
  }

  func testASmallDifferenceAfterALargeOneClearsTheCorrection() {
    let (time, manual) = corrected(clockOffBy: 45)
    time.observe(serverDate: truth)
    manual.set(now: truth.addingTimeInterval(1))
    time.observe(serverDate: truth)
    XCTAssertEqual(time.offsetSeconds, 0)
  }

  func testSleepingFollowsTheBaseClock() async throws {
    let (time, manual) = corrected(clockOffBy: 45)
    time.observe(serverDate: truth)
    let finished = Locked(false)
    let sleeper = Task {
      try await time.sleep(for: 5)
      finished.set(true)
    }
    while manual.pendingSleepers == 0 { await Task.yield() }
    await manual.advance(by: 4.9)
    XCTAssertFalse(finished.value)
    await manual.advance(by: 0.1)
    try await sleeper.value
    XCTAssertTrue(finished.value)
  }
}
