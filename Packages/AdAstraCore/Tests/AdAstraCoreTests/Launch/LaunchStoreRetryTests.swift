@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class LaunchStoreRetryTests: XCTestCase {
  private func retries(_ harness: LaunchStoreHarness, from first: Int, through last: Int, after seconds: Double) async {
    for count in first ... last {
      let waiting = await harness.sleepers(1)
      XCTAssertTrue(waiting)
      await harness.time.advance(by: seconds)
      let read = await harness.requests(count)
      XCTAssertTrue(read)
    }
  }

  func testFailuresAfterASlowFileStillWaitAtMostThirtySeconds() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.launch(refresh: 3600))
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    var ok = await harness.file()
    XCTAssertTrue(ok)
    ok = await harness.sleepers(1)
    XCTAssertTrue(ok)
    harness.fetcher.reply(.failure(URLError(.timedOut)))
    await harness.time.advance(by: 3600)
    ok = await harness.requests(2)
    XCTAssertTrue(ok)
    await retries(harness, from: 3, through: 6, after: 30)
  }

  func testASuccessBetweenFailuresStartsTheCountAgain() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.launch())
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    var ok = await harness.file()
    XCTAssertTrue(ok)
    harness.fetcher.reply(.failure(URLError(.timedOut)))
    await retries(harness, from: 2, through: 3, after: 5)
    harness.serve(harness.launch())
    await retries(harness, from: 4, through: 4, after: 5)
    ok = await harness.sleepers(1)
    XCTAssertTrue(ok)
    harness.fetcher.reply(.failure(URLError(.timedOut)))
    await retries(harness, from: 5, through: 7, after: 5)
  }

  func testAMomentsFileForAnotherVideoCountsAsAFailure() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(Fixture.json(["schemaVersion": 1, "videoId": "talk-2", "moments": []]))
    harness.store.request(moments: "talk-1", at: harness.momentsURL)
    var ok = await harness.sleepers(1)
    XCTAssertTrue(ok)
    XCTAssertNil(harness.store.momentsFile("talk-1"))
    harness.serve(harness.momentsData)
    await harness.time.advance(by: 5)
    ok = await waitUntil { harness.store.momentsFile("talk-1") != nil }
    XCTAssertTrue(ok)
  }

  func testAMomentsFileIsNotReadAgainWhateverTheTime() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.momentsData)
    harness.store.request(moments: "talk-1", at: harness.momentsURL)
    var ok = await waitUntil { harness.store.momentsFile("talk-1") != nil }
    XCTAssertTrue(ok)
    await harness.time.advance(by: 7200)
    ok = await harness.requests(1)
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.fetcher.requests.count, 1)
  }
}
