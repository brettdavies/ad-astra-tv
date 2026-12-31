import AdAstraCore
import XCTest

/// The same kind of thing answers the same way on every page, unless it is named here.
final class ButtonTableTests: XCTestCase {
  private struct Line {
    let name: String
    let playPause: String
    let select: Select
  }

  private func line(_ situation: some RemoteSituation) -> Line {
    let buttons = situation.buttons
    let playPause = switch buttons.playPause {
    case let .app(act): "\(act)"
    case let .system(answer): "\(answer)"
    case .swallowed, .passedOn: "nothing"
    }
    return Line(name: "\(type(of: situation)).\(situation)", playPause: playPause, select: buttons.select)
  }

  func testEveryStillPlaysAndOpensTheSameButOnATogetherPage() {
    let stills = [
      line(GallerySituation.firstStill), line(GallerySituation.still), line(BrowseSituation.still),
      line(BrowseSituation.stillBelow), line(BrowseSituation.stillBelowWithoutYearMenu), line(SearchSituation.still),
      line(SearchSituation.stillBelow), line(TogetherSituation.still), line(TogetherSituation.stillBelow),
      line(TogetherSituation.stillBelowWithoutYearMenu),
    ]
    let others = stills.filter { $0.playPause != "playsStill" || $0.select != .opensPageOrPlays }

    XCTAssertEqual(
      others.map { "\($0.name): \($0.playPause), \($0.select)" },
      [
        "TogetherSituation.still: starts, chooses",
        "TogetherSituation.stillBelow: starts, chooses",
        "TogetherSituation.stillBelowWithoutYearMenu: starts, chooses",
      ]
    )
  }

  func testEveryControlIsPressedBySelectAndPlayPauseActsOnlyOnTogetherAndMissionPages() {
    let controls = [
      line(GallerySituation.control), line(GallerySituation.nothingToPlay), line(BrowseSituation.control),
      line(SearchSituation.tryAgain), line(TogetherSituation.control), line(TogetherListTop.top),
      line(MissionSituation.control), line(PlainSituation.countdown), line(PlainSituation.settings),
    ]

    XCTAssertEqual(controls.filter { $0.select != .pressesControl }.map(\.name), [])
    XCTAssertEqual(
      controls.filter { $0.playPause != "nothing" }.map { "\($0.name): \($0.playPause)" },
      [
        "TogetherSituation.control: starts",
        "TogetherListTop.top: starts",
        "MissionSituation.control: pressesFirstButton",
      ]
    )
  }
}
