@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

@MainActor
final class MomentsFeedTests: XCTestCase {
  private func video(launch: String? = "launch-a", moments: URL? = nil) -> Video {
    Video(
      id: "talk-1", kind: .postedVideo, title: "A talk", description: "About it.",
      date: Fixture.liftoff, launchID: launch, momentsURL: moments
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
    let feed = MomentsFeed(video: video(), store: harness.store, allowsMomentsFile: true)
    feed.ask(in: nil)
    feed.ask(in: catalog(url: nil))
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
    let feed = MomentsFeed(video: video(), store: harness.store, allowsMomentsFile: true)
    let other = MomentsFeed(video: video(), store: harness.store, allowsMomentsFile: true)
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
    let feed = MomentsFeed(video: video(), store: harness.store, allowsMomentsFile: true)
    feed.release()
    XCTAssertNotNil(harness.store.launchFile("launch-a"))
  }

  func testNothingIsAskedForAfterReleasing() throws {
    let harness = try LaunchStoreHarness(test: self)
    let feed = MomentsFeed(video: video(), store: harness.store, allowsMomentsFile: true)
    feed.release()
    feed.ask(in: catalog(url: harness.launchURL))
    XCTAssertTrue(harness.fetcher.requests.isEmpty)
  }

  func testAMomentsFileIsAskedForInsteadWhenTheVideoHasOne() async throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.momentsData)
    let feed = MomentsFeed(video: video(launch: nil, moments: harness.momentsURL), store: harness.store, allowsMomentsFile: true)
    feed.ask(in: nil)
    let ok = await waitUntil { feed.momentsFile != nil }
    XCTAssertTrue(ok)
    XCTAssertEqual(feed.momentsFile?.entries.map(\.title), ["Opening"])
    XCTAssertNil(feed.launchFile)
    feed.release()
    XCTAssertNil(harness.store.momentsFile("talk-1"))
  }

  func testAFeatureThatWantsOnlyTheLaunchFileNeverAsksForTheMomentsFile() throws {
    let harness = try LaunchStoreHarness(test: self)
    harness.serve(harness.momentsData)
    let feed = MomentsFeed(video: video(launch: nil, moments: harness.momentsURL), store: harness.store, allowsMomentsFile: false)
    feed.ask(in: nil)
    XCTAssertTrue(harness.fetcher.requests.isEmpty)
    feed.release()
  }
}
