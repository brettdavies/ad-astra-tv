@testable import AdAstraCore
import XCTest

final class TogetherLibraryTests: XCTestCase {
  private typealias Build = TogetherBuilder

  private func offered(_ videos: [Video], _ launches: [LaunchEntry]) -> [String] {
    Build.ids(TogetherLibrary.videos(in: NarrowingBuilder.catalog(videos, launches)))
  }

  func testAFinishedBroadcastOfAFlownLaunchIsOffered() {
    XCTAssertEqual(offered([Build.video("a", launch: "L")], [Build.launch("L")]), ["a"])
  }

  func testALiveBroadcastIsNotOffered() {
    XCTAssertEqual(offered([Build.video("a", launch: "L", state: .live)], [Build.launch("L")]), [])
  }

  func testAnUpcomingBroadcastIsNotOffered() {
    XCTAssertEqual(offered([Build.video("a", launch: "L", state: .upcoming, stream: false)], [Build.launch("L")]), [])
  }

  func testAPostedVideoIsNotOffered() {
    XCTAssertEqual(offered([Build.video("a", launch: "L", kind: .postedVideo)], [Build.launch("L")]), [])
  }

  func testABroadcastWithoutAStreamIsNotOffered() {
    XCTAssertEqual(offered([Build.video("a", launch: "L", stream: false)], [Build.launch("L")]), [])
  }

  func testABroadcastWithoutALaunchIsNotOffered() {
    XCTAssertEqual(offered([Build.video("a")], [Build.launch("L")]), [])
    XCTAssertEqual(offered([Build.video("a", launch: "gone")], [Build.launch("L")]), [])
  }

  func testALaunchWithAPlannedLiftoffIsNotOffered() {
    let planned = Build.launch("L", planned: ManifestBuilder.date("2026-12-30T18:00:00Z"))
    XCTAssertEqual(offered([Build.video("a", launch: "L")], [planned]), [])
  }

  func testALaunchWithoutAFileAddressIsNotOffered() {
    XCTAssertEqual(offered([Build.video("a", launch: "L")], [Build.launch("L", url: nil)]), [])
  }

  func testTwoBroadcastsOfOneLaunchOfferTheNewest() {
    let older = Build.video("older", "2026-12-18T18:00:00Z", launch: "L")
    let newer = Build.video("newer", "2026-12-19T18:00:00Z", launch: "L")
    XCTAssertEqual(offered([older, newer], [Build.launch("L")]), ["newer"])
    XCTAssertEqual(offered([newer, older], [Build.launch("L")]), ["newer"])
  }

  func testANewerBroadcastThatCannotPlayDoesNotHideAnOlderOne() {
    let older = Build.video("older", "2026-12-18T18:00:00Z", launch: "L")
    let newer = Build.video("newer", "2026-12-19T18:00:00Z", launch: "L", stream: false)
    XCTAssertEqual(offered([older, newer], [Build.launch("L")]), ["older"])
  }

  func testTheListIsNewestFirstAndEqualDatesGoByID() {
    let videos = [
      Build.video("b", "2026-12-19T18:00:00Z", launch: "L2"), Build.video("c", "2026-12-20T18:00:00Z", launch: "L3"),
      Build.video("a", "2026-12-19T18:00:00Z", launch: "L1"),
    ]
    XCTAssertEqual(offered(videos, [Build.launch("L1"), Build.launch("L2"), Build.launch("L3")]), ["c", "a", "b"])
  }

  func testTheFleetOffersItsEightFlownLaunchesNewestFirst() {
    XCTAssertEqual(
      Build.ids(TogetherLibrary.videos(in: Build.fleet)), ["s1", "f1", "n1", "f2", "f3", "h1", "s2", "old"]
    )
  }

  func testALaunchThatIsNotSignedOffIsNeitherOfferedNorCountedAndLeavesTheMenuWhenItWasTheOnlyOneOfItsRocket() {
    XCTAssertEqual(offered([Build.video("a", launch: "L")], [Build.launch("L", signed: false)]), [])
    let launches = Build.fleetLaunches.map { $0.id == "L-h1" ? Build.launch("L-h1", .falconHeavy, .land, signed: false) : $0 }
    let catalog = NarrowingBuilder.catalog(NarrowingBuilder.fleetVideos, launches)
    XCTAssertEqual(Build.ids(TogetherLibrary.videos(in: catalog)), ["s1", "f1", "n1", "f2", "f3", "s2", "old"])
    let page = Build.page(catalog)
    XCTAssertEqual(page.countLabel, "5 launches")
    XCTAssertEqual(page.rockets, [.falcon9, .starship])
    XCTAssertEqual(Build.page(catalog, LaunchChoice(rocket: .falconHeavy)).choice, LaunchChoice())
  }
}
