@testable import AdAstraCore
import XCTest

final class ControlRulesRowTests: XCTestCase {
  private let now = MultiviewFixture.now

  private func catalog(_ videos: [Video]) -> Catalog {
    Catalog(generatedAt: now, refreshSeconds: 10, videos: videos, launches: [])
  }

  private func recording(_ id: String, minutesAgo: Double, kind: VideoKind = .broadcast) -> Video {
    Video(
      id: id, kind: kind, title: id, description: "", date: now.addingTimeInterval(-minutesAgo * 60),
      state: kind == .postedVideo ? nil : .ended, streamURL: URL(string: "https://example.com/\(id).m3u8"),
      durationSeconds: 600
    )
  }

  private func ids(_ videos: [Video]) -> [String] { videos.map(\.id) }

  func testTheRowLeavesOutWhatIsShowingAndKeepsLiveFirst() {
    let all = catalog([
      recording("old", minutesAgo: 500), MultiviewFixture.video("a", minutesAgo: 3),
      MultiviewFixture.video("b", minutesAgo: 1), recording("new", minutesAgo: 60),
    ])
    XCTAssertEqual(ids(ControlRules.row(in: all, filters: VideoFilters(), showing: ["a"], lead: nil, now: now)), ["b", "new", "old"])
  }

  func testTheRowKeepsBothKindsWhenBothAreOn() {
    let all = catalog([
      recording("video", minutesAgo: 10, kind: .postedVideo), recording("show", minutesAgo: 20),
    ])
    XCTAssertEqual(ids(ControlRules.row(in: all, filters: VideoFilters(), showing: [], lead: nil, now: now)), ["video", "show"])
  }

  func testWithBroadcastsOnTheRowHoldsNoPostedVideo() {
    let all = catalog([
      recording("video", minutesAgo: 10, kind: .postedVideo), recording("show", minutesAgo: 20),
    ])
    let row = ControlRules.row(
      in: all, filters: VideoFilters(showsBroadcasts: true, showsVideos: false), showing: [], lead: nil, now: now
    )
    XCTAssertEqual(ids(row), ["show"])
  }

  func testWithVideosOnTheRowHoldsNoFinishedBroadcast() {
    let all = catalog([
      recording("video", minutesAgo: 10, kind: .postedVideo), recording("show", minutesAgo: 20),
    ])
    let row = ControlRules.row(
      in: all, filters: VideoFilters(showsBroadcasts: false, showsVideos: true), showing: [], lead: nil, now: now
    )
    XCTAssertEqual(ids(row), ["video"])
  }

  func testWithBothKindsOffTheRowIsEmpty() {
    let all = catalog([
      recording("video", minutesAgo: 10, kind: .postedVideo), recording("show", minutesAgo: 20),
    ])
    let row = ControlRules.row(
      in: all, filters: VideoFilters(showsBroadcasts: false, showsVideos: false), showing: [], lead: nil, now: now
    )
    XCTAssertTrue(row.isEmpty)
  }

  func testALiveVideoStaysWhateverTheChoiceIs() {
    let all = catalog([
      MultiviewFixture.video("a", minutesAgo: 3), recording("show", minutesAgo: 20),
      recording("video", minutesAgo: 10, kind: .postedVideo),
    ])
    let broadcastsOff = VideoFilters(showsBroadcasts: false, showsVideos: true)
    let bothOff = VideoFilters(showsBroadcasts: false, showsVideos: false)
    XCTAssertEqual(ids(ControlRules.row(in: all, filters: broadcastsOff, showing: [], lead: nil, now: now)), ["a", "video"])
    XCTAssertEqual(ids(ControlRules.row(in: all, filters: bothOff, showing: [], lead: nil, now: now)), ["a"])
  }

  func testALeadStaysFirstWithAKindOff() {
    let all = catalog([
      MultiviewFixture.video("a", minutesAgo: 3), MultiviewFixture.video("b", minutesAgo: 1),
      recording("show", minutesAgo: 20), recording("video", minutesAgo: 10, kind: .postedVideo),
    ])
    let broadcastsOff = VideoFilters(showsBroadcasts: false, showsVideos: true)
    XCTAssertEqual(ids(ControlRules.row(in: all, filters: broadcastsOff, showing: [], lead: "a", now: now)), ["a", "b", "video"])
  }

  func testTheRowStopsAtTwentyAfterTheShownOnesAreLeftOut() {
    let many = (1 ... 30).map { recording("r\($0)", minutesAgo: Double($0)) }
    let row = ControlRules.row(in: catalog(many), filters: VideoFilters(), showing: ["r1", "r2"], lead: nil, now: now)
    XCTAssertEqual(row.count, 20)
    XCTAssertEqual(row.first?.id, "r3")
  }

  func testALeadComesFirstWhereverItWouldHaveBeen() {
    let all = catalog([
      MultiviewFixture.video("a", minutesAgo: 1), MultiviewFixture.video("b", minutesAgo: 2), recording("r", minutesAgo: 30),
    ])
    XCTAssertEqual(ids(ControlRules.row(in: all, filters: VideoFilters(), showing: [], lead: "r", now: now)), ["r", "a", "b"])
  }

  func testALeadThatIsShowingOrUnknownChangesNothing() {
    let all = catalog([MultiviewFixture.video("a", minutesAgo: 1), MultiviewFixture.video("b", minutesAgo: 2)])
    XCTAssertEqual(ids(ControlRules.row(in: all, filters: VideoFilters(), showing: ["a"], lead: "a", now: now)), ["b"])
    XCTAssertEqual(ids(ControlRules.row(in: all, filters: VideoFilters(), showing: [], lead: "missing", now: now)), ["a", "b"])
  }

  func testAnEndedBroadcastWithoutAnAddressIsNotInTheRow() {
    var gone = recording("gone", minutesAgo: 90)
    gone.streamURL = nil
    XCTAssertEqual(ids(ControlRules.row(in: catalog([gone, recording("kept", minutesAgo: 80)]), filters: VideoFilters(), showing: [], lead: nil, now: now)), ["kept"])
  }
}

final class ControlRulesNewestTests: XCTestCase {
  func testTheNewestOfSeveralIsTheLatestDateAndAnEmptyListHasNone() {
    let videos = [
      MultiviewFixture.video("old", minutesAgo: 9), MultiviewFixture.video("new", minutesAgo: 1),
      MultiviewFixture.video("mid", minutesAgo: 5),
    ]
    XCTAssertEqual(ControlRules.newest(videos)?.id, "new")
    XCTAssertNil(ControlRules.newest([]))
  }

  func testAtieOnTheDateTakesTheLowerID() {
    let videos = [MultiviewFixture.video("b", minutesAgo: 1), MultiviewFixture.video("a", minutesAgo: 1)]
    XCTAssertEqual(ControlRules.newest(videos)?.id, "a")
  }
}
