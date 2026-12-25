@testable import AdAstraCore
import XCTest

final class VideoFiltersChoiceTests: XCTestCase {
  private let broadcasts = VideoFilters(showsBroadcasts: true, showsVideos: false)
  private let both = VideoFilters(showsBroadcasts: true, showsVideos: true)
  private let posted = VideoFilters(showsBroadcasts: false, showsVideos: true)

  func testTheThreeChoicesComeInTheOrderSettingsSteps() {
    XCTAssertEqual(VideoFilters.choices, [broadcasts, both, posted])
    XCTAssertEqual(VideoFilters.choices.first, .firstChoice)
  }

  func testNoFilterAtAllStillMeansEverything() {
    XCTAssertEqual(VideoFilters(), both)
  }

  func testEachChoiceStepsToTheNextAndTheLastGoesRound() {
    XCTAssertEqual(broadcasts.next, both)
    XCTAssertEqual(both.next, posted)
    XCTAssertEqual(posted.next, broadcasts)
  }

  func testABothOffPairReadsAsBroadcastsAndStepsFromThere() {
    let neither = VideoFilters(showsBroadcasts: false, showsVideos: false)

    XCTAssertEqual(neither.normalized, broadcasts)
    XCTAssertEqual(neither.next, both)
    for choice in VideoFilters.choices { XCTAssertEqual(choice.normalized, choice) }
  }

  func testEachChoiceHasItsOwnTitle() {
    XCTAssertEqual(broadcasts.title, "Broadcasts")
    XCTAssertEqual(both.title, "Broadcasts and Posted Videos")
    XCTAssertEqual(posted.title, "Posted Videos")
    XCTAssertEqual(VideoFilters(showsBroadcasts: false, showsVideos: false).title, "Broadcasts")
  }
}
