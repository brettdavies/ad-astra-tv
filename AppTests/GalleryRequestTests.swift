import AdAstraCore
@testable import AdAstraTV
import XCTest

@MainActor
final class GalleryRequestTests: XCTestCase {
  private func live(_ id: String) -> Video {
    Video(id: id, kind: .broadcast, title: id, description: "", date: Date(timeIntervalSince1970: 0), state: .live)
  }

  private func request(_ live: [Video]) throws -> AppRequest? {
    try AppRequest.watchLive(AppFixture(test: self).model.services.offered(live))
  }

  func testOneLiveVideoIsWatchedDirectly() throws {
    guard case let .watch(video, _)? = try request([live("a")]) else {
      return XCTFail("one live video did not give a watch request")
    }
    XCTAssertEqual(video.id, "a")
  }

  func testSeveralLiveVideosOpenTheLayoutWithNoSoundChoice() throws {
    guard case let .multiview(.live(sound))? = try request([live("a"), live("b")]) else {
      return XCTFail("two live videos did not give a layout request")
    }
    XCTAssertNil(sound)
  }

  func testNothingLiveGivesNoRequest() throws {
    XCTAssertNil(try request([]))
  }
}
