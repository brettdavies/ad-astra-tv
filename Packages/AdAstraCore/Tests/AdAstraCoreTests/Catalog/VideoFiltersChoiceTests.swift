@testable import AdAstraCore
import XCTest

final class VideoFiltersChoiceTests: XCTestCase {
  private let broadcasts = VideoFilters(showsBroadcasts: true, showsVideos: false)
  private let both = VideoFilters(showsBroadcasts: true, showsVideos: true)
  private let posted = VideoFilters(showsBroadcasts: false, showsVideos: true)

  func testTheThreeChoicesComeInTheMenusOrder() {
    XCTAssertEqual(VideoFilters.choices, [broadcasts, both, posted])
    XCTAssertEqual(VideoFilters.choices.first, .firstChoice)
  }

  func testABothOffPairReadsAsBroadcasts() {
    let neither = VideoFilters(showsBroadcasts: false, showsVideos: false)

    XCTAssertEqual(neither.normalized, broadcasts)
    for choice in VideoFilters.choices { XCTAssertEqual(choice.normalized, choice) }
  }

  func testEachChoiceHasItsOwnTitle() {
    XCTAssertEqual(broadcasts.title, "Livestreams")
    XCTAssertEqual(both.title, "Livestreams and Clips")
    XCTAssertEqual(posted.title, "Clips")
    XCTAssertEqual(VideoFilters(showsBroadcasts: false, showsVideos: false).title, "Livestreams")
  }
}
