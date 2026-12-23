import AdAstraCore
@testable import AdAstraTV
import XCTest

final class GalleryRequestTests: XCTestCase {
  private func live(_ id: String) -> Video {
    Video(id: id, kind: .broadcast, title: id, description: "", date: Date(timeIntervalSince1970: 0), state: .live)
  }

  func testOneLiveVideoIsWatchedDirectly() {
    guard case let .watch(video, _)? = AppRequest.watchLive([live("a")]) else {
      return XCTFail("one live video did not give a watch request")
    }
    XCTAssertEqual(video.id, "a")
  }

  func testSeveralLiveVideosOpenTheLayoutWithNoSoundChoice() {
    guard case let .multiview(.live(sound))? = AppRequest.watchLive([live("a"), live("b")]) else {
      return XCTFail("two live videos did not give a layout request")
    }
    XCTAssertNil(sound)
  }

  func testNothingLiveGivesNoRequest() {
    XCTAssertNil(AppRequest.watchLive([]))
  }
}
