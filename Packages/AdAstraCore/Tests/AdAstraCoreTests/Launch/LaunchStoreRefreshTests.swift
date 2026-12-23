@testable import AdAstraCore
import AdAstraTestSupport
import Observation
import XCTest

@MainActor
final class LaunchStoreRefreshTests: XCTestCase {
  func testItReadsAgainAfterTheFilesOwnRefreshSeconds() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.launch(refresh: 60))
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    var ok = await harness.sleepers(1)
    XCTAssertTrue(ok)
    await harness.time.advance(by: 59)
    XCTAssertEqual(harness.fetcher.requests.count, 1)
    await harness.time.advance(by: 1)
    ok = await harness.requests(2)
    XCTAssertTrue(ok)
  }

  func testThreeFailedReadsMeanThirtySecondsBetweenTriesAndASuccessReturnsToNormal() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.fetcher.reply(.failure(URLError(.timedOut)))
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    var ok = await harness.requests(1)
    XCTAssertTrue(ok)
    for count in 2 ... 3 {
      ok = await harness.sleepers(1)
      XCTAssertTrue(ok)
      await harness.time.advance(by: 5)
      ok = await harness.requests(count)
      XCTAssertTrue(ok)
    }
    ok = await harness.sleepers(1)
    XCTAssertTrue(ok)
    harness.serve(harness.launch(refresh: 5))
    await harness.time.advance(by: 29)
    XCTAssertEqual(harness.fetcher.requests.count, 3)
    await harness.time.advance(by: 1)
    ok = await harness.requests(4)
    XCTAssertTrue(ok)
    ok = await harness.file()
    XCTAssertTrue(ok)
    ok = await harness.sleepers(1)
    XCTAssertTrue(ok)
    await harness.time.advance(by: 5)
    ok = await harness.requests(5)
    XCTAssertTrue(ok)
  }

  func testAFailedReadKeepsTheLastGoodFile() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.launch())
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    var ok = await harness.file()
    XCTAssertTrue(ok)
    let good = harness.store.launchFile("launch-a")
    harness.fetcher.reply(.failure(URLError(.notConnectedToInternet)))
    ok = await harness.sleepers(1)
    XCTAssertTrue(ok)
    await harness.time.advance(by: 5)
    ok = await harness.requests(2)
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.store.launchFile("launch-a"), good)
  }

  func testAFileForAnotherLaunchOrBrokenDataCountsAsAFailure() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.launch("launch-b"))
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    var ok = await harness.requests(1)
    XCTAssertTrue(ok)
    XCTAssertNil(harness.store.launchFile("launch-a"))
    harness.serve(Data("not json".utf8))
    ok = await harness.sleepers(1)
    XCTAssertTrue(ok)
    await harness.time.advance(by: 5)
    ok = await harness.requests(2)
    XCTAssertTrue(ok)
    XCTAssertNil(harness.store.launchFile("launch-a"))
    harness.serve(harness.launch())
    ok = await harness.sleepers(1)
    XCTAssertTrue(ok)
    await harness.time.advance(by: 5)
    ok = await harness.file()
    XCTAssertTrue(ok)
  }

  func testTheServerDateHeaderFeedsTheCorrectedClock() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.launch(), serverDate: harness.time.now.addingTimeInterval(45))
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    let ok = await harness.file()
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.corrected.offsetSeconds, 45)
  }

  func testAMomentsFileThatFailsIsTriedAgainUntilItArrives() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.fetcher.reply(.failure(URLError(.timedOut)))
    harness.store.request(moments: "talk-1", at: harness.momentsURL)
    var ok = await harness.sleepers(1)
    XCTAssertTrue(ok)
    harness.serve(harness.momentsData)
    await harness.time.advance(by: 5)
    ok = await waitUntil { harness.store.momentsFile("talk-1") != nil }
    XCTAssertTrue(ok)
    XCTAssertNil(harness.store.launchFile("talk-1"))
  }

  func testAScreenWatchingTheStoreIsToldWhenTheFileArrives() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.launch())
    let changed = Locked(false)
    withObservationTracking {
      _ = harness.store.launchFile("launch-a")
    } onChange: {
      changed.set(true)
    }
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    let ok = await waitUntil { changed.value }
    XCTAssertTrue(ok)
  }

  func testOnlyAnAcceptedFileFeedsTheCorrectedClock() async throws {
    let harness = try LaunchStoreHarness(test: self)
    let skewed = harness.time.now.addingTimeInterval(45)
    harness.serve(harness.launch("launch-b"), serverDate: skewed)
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    var ok = await harness.requests(1)
    XCTAssertTrue(ok)
    harness.serve(Data("not json".utf8), serverDate: skewed)
    ok = await harness.sleepers(1)
    XCTAssertTrue(ok)
    await harness.time.advance(by: 5)
    ok = await harness.requests(2)
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.corrected.offsetSeconds, 0)
  }
}
