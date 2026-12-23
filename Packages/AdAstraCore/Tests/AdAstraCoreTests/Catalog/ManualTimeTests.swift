import AdAstraTestSupport
import XCTest

@testable import AdAstraCore

final class ManualTimeTests: XCTestCase {
  func testSleepersWakeInDeadlineOrderAsTimeAdvances() async {
    let time = ManualTime()
    let woke = Locked<[String]>([])
    let long = Task { try? await time.sleep(for: 10); woke.append("long") }
    let short = Task { try? await time.sleep(for: 3); woke.append("short") }
    while time.pendingSleepers < 2 { await Task.yield() }
    await time.advance(by: 2.9)
    XCTAssertEqual(woke.value, [])
    await time.advance(by: 0.1)
    XCTAssertEqual(woke.value, ["short"])
    await time.advance(by: 7)
    await long.value
    await short.value
    XCTAssertEqual(woke.value, ["short", "long"])
  }

  func testCancellingASleeperEndsItWithoutAdvancing() async {
    let time = ManualTime()
    let task = Task { try await time.sleep(for: 100) }
    while time.pendingSleepers == 0 { await Task.yield() }
    task.cancel()
    do {
      try await task.value
      XCTFail("expected cancellation")
    } catch {
      XCTAssertTrue(error is CancellationError)
    }
    XCTAssertEqual(time.pendingSleepers, 0)
  }

  func testSleepingInACancelledTaskEndsAtOnce() async {
    let time = ManualTime()
    let task = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      try await time.sleep(for: 100)
    }
    let result = await task.result
    XCTAssertThrowsError(try result.get())
    XCTAssertEqual(time.pendingSleepers, 0)
  }
}
