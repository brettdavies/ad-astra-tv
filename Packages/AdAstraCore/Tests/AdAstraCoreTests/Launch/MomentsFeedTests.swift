@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class MomentsFeedTests: XCTestCase {
  private func video() -> Video {
    Video(
      id: "talk-1", title: "A talk", description: "About it.",
      date: Fixture.liftoff, state: .ended, launchID: "launch-a"
    )
  }

  private func catalog(url: URL?) -> Catalog {
    Catalog(
      generatedAt: Fixture.liftoff, refreshSeconds: 60, videos: [],
      launches: [LaunchEntry(id: "launch-a", title: "A launch", url: url)]
    )
  }

  func testNothingIsAskedForUntilTheCatalogHasTheAddress() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.launch())
    let feed = MomentsFeed(video: video(), store: harness.store)
    feed.ask(in: nil)
    feed.ask(in: catalog(url: nil))
    await settle()
    XCTAssertTrue(harness.fetcher.requests.isEmpty)
    feed.ask(in: catalog(url: harness.launchURL))
    let ok = await harness.file()
    XCTAssertTrue(ok)
    XCTAssertEqual(feed.launchFile?.id, "launch-a")
    feed.release()
  }

  func testAskingAgainDoesNotAskTwiceAndReleasingGivesItBackOnce() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.launch())
    let feed = MomentsFeed(video: video(), store: harness.store)
    let other = MomentsFeed(video: video(), store: harness.store)
    for _ in 0 ..< 3 { feed.ask(in: catalog(url: harness.launchURL)) }
    other.ask(in: catalog(url: harness.launchURL))
    let ok = await harness.file()
    XCTAssertTrue(ok)
    feed.release()
    feed.release()
    XCTAssertNotNil(harness.store.launchFile("launch-a"), "the other feature's request was given back")
    other.release()
    XCTAssertNil(harness.store.launchFile("launch-a"))
  }

  func testAFeatureThatNeverAskedGivesBackNothing() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.launch())
    harness.store.request(launch: "launch-a", at: harness.launchURL)
    let ok = await harness.file()
    XCTAssertTrue(ok)
    let feed = MomentsFeed(video: video(), store: harness.store)
    feed.release()
    XCTAssertNotNil(harness.store.launchFile("launch-a"))
  }

  func testNothingIsAskedForAfterReleasing() async throws {
    let harness = try LaunchStoreHarness(test: self)
    let feed = MomentsFeed(video: video(), store: harness.store)
    feed.release()
    feed.ask(in: catalog(url: harness.launchURL))
    await settle()
    XCTAssertTrue(harness.fetcher.requests.isEmpty)
  }
}
