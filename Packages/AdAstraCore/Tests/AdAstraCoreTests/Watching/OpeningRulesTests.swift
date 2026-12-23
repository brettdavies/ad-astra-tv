@testable import AdAstraCore
import XCTest

final class OpeningRulesTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  private func video(
    _ id: String, _ state: BroadcastState? = .live, minutesAgo: Double = 0, stream: Bool = true
  ) -> Video {
    Video(
      id: id, kind: state == nil ? .postedVideo : .broadcast, title: "Title \(id)", description: "",
      date: now.addingTimeInterval(-minutesAgo * 60), state: state,
      streamURL: stream ? URL(string: "https://video.example/\(id).m3u8") : nil
    )
  }

  private func catalog(_ videos: [Video], generatedSecondsAgo: Double = 30) -> Catalog {
    Catalog(
      generatedAt: now.addingTimeInterval(-generatedSecondsAgo), refreshSeconds: 60, videos: videos, launches: []
    )
  }

  private func opening(
    _ videos: [Video], remembered: MultiviewMode? = nil, generatedSecondsAgo: Double = 30
  ) -> Opening {
    OpeningRules.opening(
      in: catalog(videos, generatedSecondsAgo: generatedSecondsAgo), now: now, remembered: remembered
    )
  }

  func testNothingLiveOpensTheGallery() {
    XCTAssertEqual(opening([]), .gallery)
    XCTAssertEqual(opening([video("old", .ended, minutesAgo: 90), video("clip", nil, minutesAgo: 5)]), .gallery)
  }

  func testAnUpcomingBroadcastIsNotLive() {
    XCTAssertEqual(opening([video("later", .upcoming, stream: false)]), .gallery)
  }

  func testOneLiveOpensThePlayerEvenWhenARecordingIsNewer() {
    let live = video("live", minutesAgo: 120)
    XCTAssertEqual(opening([video("fresh-clip", nil, minutesAgo: 1), live]), .player(live))
  }

  func testTwoLiveOpenTheSplitWithTheNewestFirst() {
    let older = video("older", minutesAgo: 30)
    let newer = video("newer", minutesAgo: 5)
    XCTAssertEqual(opening([older, newer]), .multiview([newer, older]))
  }

  func testFiveLiveTheFirstTimeOpenTheFourNewest() {
    let all = (1 ... 5).map { video("v\($0)", minutesAgo: Double($0) * 10) }
    XCTAssertEqual(opening(all.reversed()), .multiview(Array(all.prefix(4))))
  }

  func testFiveLiveWithTwoRememberedOpenTheTwoNewest() {
    let all = (1 ... 5).map { video("v\($0)", minutesAgo: Double($0) * 10) }
    XCTAssertEqual(opening(all, remembered: .two), .multiview(Array(all.prefix(2))))
  }

  func testFiveLiveWithFourRememberedOpenTheFourNewest() {
    let all = (1 ... 5).map { video("v\($0)", minutesAgo: Double($0) * 10) }
    XCTAssertEqual(opening(all, remembered: .upToFour), .multiview(Array(all.prefix(4))))
  }

  func testTwoLiveWithFourRememberedOpenBoth() {
    let a = video("a", minutesAgo: 1)
    let b = video("b", minutesAgo: 2)
    XCTAssertEqual(opening([b, a], remembered: .upToFour), .multiview([a, b]))
  }

  func testTheSameStartTimeFallsBackToTheIdSoTheOrderIsStable() {
    let a = video("a", minutesAgo: 5)
    let b = video("b", minutesAgo: 5)
    XCTAssertEqual(opening([b, a]), .multiview([a, b]))
  }

  func testAFilterCannotHideALiveVideo() {
    let live = video("live")
    XCTAssertEqual(opening([live, video("clip", nil)]), .player(live))
  }

  func testLiveEntriesOfAnOldSavedCopyDoNotCount() {
    let live = video("live")
    XCTAssertEqual(opening([live], generatedSecondsAgo: 599), .player(live))
    XCTAssertEqual(opening([live], generatedSecondsAgo: 600), .gallery)
  }

  func testIsLiveFollowsTheSameRules() {
    let live = video("live")
    let ended = video("done", .ended)
    let all = catalog([live, ended])
    XCTAssertTrue(OpeningRules.isLive("live", in: all, now: now))
    XCTAssertFalse(OpeningRules.isLive("done", in: all, now: now))
    XCTAssertFalse(OpeningRules.isLive("missing", in: all, now: now))
    let stale = catalog([live], generatedSecondsAgo: 601)
    XCTAssertFalse(OpeningRules.isLive("live", in: stale, now: now))
  }

  func testAnIdMustBeOneThePlayerCatalogCouldHold() {
    for id in ["a", "sample-3", "launch_2", "A1-b_2", String(repeating: "a", count: 64)] {
      XCTAssertTrue(OpeningRules.isCatalogID(id), id)
    }
    for id in ["", "a.b", "..", "a b", "a/b", "https://x", String(repeating: "a", count: 65)] {
      XCTAssertFalse(OpeningRules.isCatalogID(id), id)
    }
  }
}
