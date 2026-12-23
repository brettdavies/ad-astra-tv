@testable import AdAstraCore
import AdAstraTestSupport
import Observation
import XCTest

@MainActor
final class LaunchStoreRequestTests: XCTestCase {
  func testNothingIsReadUntilAScreenAsks() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.launch())
    XCTAssertTrue(harness.fetcher.requests.isEmpty)
    XCTAssertNil(harness.store.launchFile("launch-a"))
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    let ok = await harness.file()
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.store.launchFile("launch-a")?.id, "launch-a")
    XCTAssertEqual(harness.fetcher.requests, [harness.launchURL])
  }

  func testTwoScreensAskingForOneLaunchKeepItReadingUntilBothLeave() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.launch())
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    var ok = await harness.file()
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.fetcher.requests.count, 1)
    harness.store.release(launch: "launch-a")
    ok = await harness.sleepers(1)
    XCTAssertTrue(ok)
    await harness.time.advance(by: 5)
    ok = await harness.requests(2)
    XCTAssertTrue(ok)
    XCTAssertNotNil(harness.store.launchFile("launch-a"))
    harness.store.release(launch: "launch-a")
    ok = await harness.sleepers(0)
    XCTAssertTrue(ok)
    XCTAssertNil(harness.store.launchFile("launch-a"))
    harness.store.release(launch: "launch-a")
    XCTAssertNil(harness.store.launchFile("launch-a"))
  }

  func testAReadInFlightWhenTheLastScreenLeavesIsCancelled() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.fetcher.reply(.hang)
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    var ok = await waitUntil { harness.fetcher.pendingRequests == 1 }
    XCTAssertTrue(ok)
    harness.store.release(launch: "launch-a")
    ok = await waitUntil { harness.fetcher.pendingRequests == 0 }
    XCTAssertTrue(ok)
    ok = await harness.sleepers(0)
    XCTAssertTrue(ok)
    XCTAssertNil(harness.store.launchFile("launch-a"))
  }

  func testAskingAgainAfterEveryoneLeftReadsAFreshCopy() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.launch())
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    var ok = await harness.file()
    XCTAssertTrue(ok)
    harness.store.release(launch: "launch-a")
    ok = await harness.sleepers(0)
    XCTAssertTrue(ok)
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    ok = await harness.requests(2)
    XCTAssertTrue(ok)
  }

  func testFourLaunchesAreReadSeparatelyAndOneLeavingStopsOnlyThatOne() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.launch("launch-a"), for: harness.launchURL)
    harness.serve(harness.launch("launch-b"), for: harness.otherURL)
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    harness.store.request(launch: "launch-b", at: harness.otherURL)
    var ok = await harness.file("launch-a")
    XCTAssertTrue(ok)
    ok = await harness.file("launch-b")
    XCTAssertTrue(ok)
    ok = await harness.sleepers(2)
    XCTAssertTrue(ok)
    harness.store.release(launch: "launch-a")
    ok = await harness.sleepers(1)
    XCTAssertTrue(ok)
    XCTAssertNil(harness.store.launchFile("launch-a"))
    XCTAssertNotNil(harness.store.launchFile("launch-b"))
  }

  func testAMomentsFileIsReadOnceAndKeptWhileAskedFor() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.momentsData)
    harness.store.request(moments: "talk-1", at: harness.momentsURL)
    var ok = await waitUntil { harness.store.momentsFile("talk-1") != nil }
    XCTAssertTrue(ok)
    ok = await harness.sleepers(0)
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.fetcher.requests.count, 1)
    harness.store.release(moments: "talk-1")
    XCTAssertNil(harness.store.momentsFile("talk-1"))
  }

  func testTheBundledSampleServesLaunchFilesFromTheApp() async throws {
    let harness = try LaunchStoreHarness(address: nil, test: self)
    harness.fetcher.reply(.hang)
    let sample = try XCTUnwrap(URL(string: "https://catalog.example/v1/launches/launch-a.json"))
    harness.store.request(launch: "launch-a", at: sample)
    let ok = await harness.requests(1)
    XCTAssertTrue(ok)
    XCTAssertEqual(harness.fetcher.requests.first?.isFileURL, true)
  }

  func testDroppingTheStoreStopsItsReading() async throws {
    let time = ManualTime(now: Fixture.date("2026-12-23T20:00:00Z"))
    let fetcher = StubFetcher()
    fetcher.reply(.file(Fixture.launchJSON(["id": "launch-a", "refreshSeconds": 5]), serverDate: nil), for: nil)
    let location = try CatalogLocation(address: "https://data.example.org/v1/catalog.json")
    var store: LaunchStore? = LaunchStore(location: location, fetcher: fetcher, time: CorrectedTime(base: time))
    try store?.request(launch: "launch-a", at: XCTUnwrap(URL(string: "https://data.example.org/v1/launches/launch-a.json")))
    var ok = await waitUntil { time.pendingSleepers == 1 }
    XCTAssertTrue(ok)
    store = nil
    ok = await waitUntil { time.pendingSleepers == 0 }
    XCTAssertTrue(ok)
  }
}
