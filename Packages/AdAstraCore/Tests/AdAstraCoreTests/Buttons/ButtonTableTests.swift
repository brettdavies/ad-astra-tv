import AdAstraCore
import XCTest

/// The same kind of thing answers the same way on every page, unless it is named here.
final class ButtonTableTests: XCTestCase {
  private struct Line {
    let name: String
    let back: String
    let playPause: String
  }

  private func line<S: RemoteSituation>(_ situation: S) -> Line {
    func words(_ answer: Answer<S.Act>) -> String {
      switch answer {
      case let .app(act): "\(act)"
      case .swallowed: "swallowed"
      case .passedOn: "nothing"
      }
    }
    let buttons = situation.buttons
    return Line(name: "\(S.self).\(situation)", back: words(buttons.back), playPause: words(buttons.playPause))
  }

  private var stills: [Line] {
    [
      line(GallerySituation.firstStill), line(GallerySituation.still), line(BrowseSituation.still),
      line(BrowseSituation.stillBelow), line(BrowseSituation.stillBelowWithoutYearMenu), line(SearchSituation.still),
      line(SearchSituation.stillBelow), line(TogetherSituation.still), line(TogetherSituation.stillBelow),
      line(TogetherSituation.stillBelowWithoutYearMenu),
    ]
  }

  private var controls: [Line] {
    [
      line(GallerySituation.control), line(GallerySituation.nothingToPlay), line(BrowseSituation.control),
      line(SearchSituation.keyboard), line(TogetherSituation.control), line(MissionSituation.control),
      line(WatchLiveSituation.onPage), line(WatchLiveSituation.onTogetherPage),
    ]
  }

  func testBackClimbsOnlyFromTheseAndTheSameOnBrowseVideosAsOnATogetherPage() {
    XCTAssertEqual(
      (stills + controls).filter { $0.back != "nothing" }.map { "\($0.name): \($0.back)" },
      [
        "GallerySituation.still: climbsToFirstStill",
        "BrowseSituation.stillBelow: climbsToYearMenu",
        "BrowseSituation.stillBelowWithoutYearMenu: climbsToFirstStill",
        "SearchSituation.stillBelow: climbsToFirstStill",
        "TogetherSituation.stillBelow: climbsToYearMenu",
        "TogetherSituation.stillBelowWithoutYearMenu: climbsToFirstStill",
        // A card or button of the Gallery climbs too: it has no page to leave.
        "GallerySituation.control: climbsToFirstStill",
      ]
    )
    let browse: [BrowseSituation] = [.still, .stillBelow, .stillBelowWithoutYearMenu, .control]
    let together: [TogetherSituation] = [.still, .stillBelow, .stillBelowWithoutYearMenu, .control]
    XCTAssertEqual(browse.map { line($0).back }, together.map { line($0).back })
  }

  func testEveryStillPlaysButOnATogetherPage() {
    XCTAssertEqual(
      stills.filter { $0.playPause != "playsStill" }.map { "\($0.name): \($0.playPause)" },
      [
        "TogetherSituation.still: starts",
        "TogetherSituation.stillBelow: starts",
        "TogetherSituation.stillBelowWithoutYearMenu: starts",
      ]
    )
  }

  func testPlayPauseOnAControlGoesToTheSystemButOnThesePages() {
    XCTAssertEqual(
      controls.filter { $0.playPause != "nothing" }.map { "\($0.name): \($0.playPause)" },
      [
        "BrowseSituation.control: swallowed",
        "SearchSituation.keyboard: swallowed",
        "TogetherSituation.control: starts",
        "MissionSituation.control: pressesFirstButton",
        // The livestream it names, but on a Together page Play/Pause stays the page's Start.
        "WatchLiveSituation.onPage: selects",
      ]
    )
  }
}
