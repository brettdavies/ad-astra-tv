@testable import AdAstraCore
import XCTest

final class VideoListTests: XCTestCase {
  private let now = ManifestBuilder.date("2026-12-23T20:00:00Z")
  private let stream = URL(string: "https://example.com/a.m3u8")!

  private func video(
    _ id: String, _ kind: VideoKind = .broadcast, state: BroadcastState? = .ended,
    at date: String = "2026-12-01T10:00:00Z", streams: Bool = true
  ) -> Video {
    Video(
      id: id, kind: kind, title: id, description: "", date: ManifestBuilder.date(date),
      state: kind == .postedVideo ? nil : state, streamURL: streams ? stream : nil
    )
  }

  private func catalog(_ videos: [Video], generatedAt: String = "2026-12-23T19:59:00Z") -> Catalog {
    Catalog(generatedAt: ManifestBuilder.date(generatedAt), refreshSeconds: 60, videos: videos, launches: [])
  }

  private func ids(_ catalog: Catalog, _ filters: VideoFilters = VideoFilters(), now: Date? = nil) -> [String] {
    VideoList.videos(in: catalog, filters: filters, now: now ?? self.now).map(\.id)
  }

  func testLiveComesFirstNewestStartFirstThenEverythingElseNewestFirst() {
    let all = catalog([
      video("old", at: "2026-10-01T10:00:00Z"),
      video("liveEarly", state: .live, at: "2026-12-23T18:00:00Z"),
      video("posted", .postedVideo, at: "2026-12-10T10:00:00Z"),
      video("liveLate", state: .live, at: "2026-12-23T19:00:00Z"),
      video("recent", at: "2026-12-20T10:00:00Z"),
    ])
    XCTAssertEqual(ids(all), ["liveLate", "liveEarly", "recent", "posted", "old"])
  }

  func testUpcomingAndFinishedWithoutAStreamAreHidden() {
    let all = catalog([
      video("soon", state: .upcoming, streams: false),
      video("gone", state: .ended, streams: false),
      video("ok"),
    ])
    XCTAssertEqual(ids(all), ["ok"])
  }

  func testEachFilterHidesItsKind() {
    let all = catalog([video("cast"), video("clip", .postedVideo, at: "2026-12-02T10:00:00Z")])
    XCTAssertEqual(ids(all, VideoFilters(showsBroadcasts: false)), ["clip"])
    XCTAssertEqual(ids(all, VideoFilters(showsVideos: false)), ["cast"])
    XCTAssertEqual(ids(all, VideoFilters(showsBroadcasts: false, showsVideos: false)), [])
  }

  func testBothFiltersOffWithOneLiveVideoLeavesThatOne() {
    let all = catalog([video("cast"), video("clip", .postedVideo), video("now", state: .live)])
    XCTAssertEqual(ids(all, VideoFilters(showsBroadcasts: false, showsVideos: false)), ["now"])
  }

  func testACopyElevenMinutesOldHidesItsLiveVideosAndNineMinutesKeepsThem() {
    let videos = [video("now", state: .live), video("past")]
    XCTAssertEqual(ids(catalog(videos, generatedAt: "2026-12-23T19:49:00Z")), ["past"])
    XCTAssertEqual(ids(catalog(videos, generatedAt: "2026-12-23T19:51:00Z")), ["now", "past"])
  }

  func testTenMinutesExactlyIsTooOld() {
    let videos = [video("now", state: .live)]
    XCTAssertEqual(ids(catalog(videos, generatedAt: "2026-12-23T19:50:01Z")), ["now"])
    XCTAssertEqual(ids(catalog(videos, generatedAt: "2026-12-23T19:50:00Z")), [])
  }

  func testACopyDatedUpToThirtySecondsAheadIsFreshAndFurtherAheadHidesOnlyItsLiveVideos() {
    let videos = [video("now", state: .live), video("past")]
    XCTAssertEqual(ids(catalog(videos, generatedAt: "2026-12-23T20:00:30Z")), ["now", "past"])
    XCTAssertEqual(ids(catalog(videos, generatedAt: "2026-12-23T20:00:31Z")), ["past"])
    XCTAssertEqual(ids(catalog(videos, generatedAt: "9999-12-31T00:00:00Z")), ["past"])
  }
}
