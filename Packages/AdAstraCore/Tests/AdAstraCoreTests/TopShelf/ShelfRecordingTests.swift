@testable import AdAstraCore
import XCTest

final class ShelfRecordingTests: XCTestCase {
  typealias Shelf = ShelfFixture

  func testARecordingIsWhatTheVideoListCallsPlayableAndNotLive() {
    let videos = [
      Shelf.video("live", live: true), Shelf.video("upcoming", state: .upcoming), Shelf.video("ended"),
      Shelf.video("nostream", stream: false), Shelf.video("posted", kind: .postedVideo),
    ]
    let catalog = Shelf.catalog(videos)
    let listed = Set(VideoList.videos(in: catalog, filters: VideoFilters(), now: Shelf.now).filter { !$0.isLive }.map(\.id))
    XCTAssertEqual(Set(videos.filter(ShelfPlan.isRecording).map(\.id)), listed)
    XCTAssertEqual(listed, ["ended", "posted"])
  }
}
