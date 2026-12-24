@testable import AdAstraCore
import XCTest

final class TogetherLandingRowTests: XCTestCase {
  private let liftoff = TogetherFixture.liftoff

  private func catalog(count: Int, landings: [Int: [String]], unsigned: Set<Int> = []) -> Catalog {
    var videos: [Video] = []
    var launches: [LaunchEntry] = []
    for number in 1 ... count {
      var video = TogetherFixture.past("v\(number)", launchID: "l\(number)")
      video.date = liftoff.addingTimeInterval(-Double(number) * 100)
      videos.append(video)
      launches.append(
        LaunchEntry(
          id: "l\(number)", title: "T\(number)", url: URL(string: "https://example.com/\(number).json"),
          landings: landings[number] ?? [], isLiftoffSignedOff: !unsigned.contains(number)
        )
      )
    }
    return Catalog(generatedAt: liftoff, refreshSeconds: 10, videos: videos, launches: launches)
  }

  private func row(_ catalog: Catalog, _ mode: TogetherMode, showing: [String] = []) -> [String] {
    TogetherRules.candidates(in: catalog, showing: showing, now: liftoff, mode: mode).map(\.id)
  }

  func testTheCatalogsLandingsDecideTheRowBeforeItsLimitOfTwentyIsApplied() {
    let list = catalog(count: 60, landings: [1: ["Booster Catch"], 25: ["Ship Catch"], 27: ["Ship Splashdown"], 40: ["Booster Landing"]])
    XCTAssertEqual(row(list, .land(.ship)), ["v25", "v27"])
    XCTAssertEqual(row(list, .land(.booster)), ["v1", "v40"])
  }

  func testTheRowStopsAtTwentyOfTheLaunchesThatHaveTheKind() {
    let boosters = Dictionary(uniqueKeysWithValues: (10 ... 59).map { ($0, ["Booster Landing"]) })
    let list = catalog(count: 60, landings: boosters)
    XCTAssertEqual(row(list, .land(.booster)), (10 ... 29).map { "v\($0)" })
  }

  func testLaunchTogetherIgnoresLandingsAndStaysTheNewestTwenty() {
    let list = catalog(count: 60, landings: [25: ["Ship Catch"]])
    XCTAssertEqual(row(list, .launch), (1 ... 20).map { "v\($0)" })
  }

  func testWhereNoLaunchHasLandingsTheLandRowIsEmpty() {
    let list = catalog(count: 60, landings: [:])
    XCTAssertEqual(row(list, .land(.booster)), [])
    XCTAssertEqual(row(list, .land(.ship)), [])
  }

  func testLaunchTogethersRowHoldsTheNewestTwentySignedOffLaunchesNotTheNewestTwenty() {
    let list = catalog(count: 60, landings: [:], unsigned: [1, 2, 3, 4, 5, 10])
    XCTAssertEqual(row(list, .launch), ([6, 7, 8, 9] + Array(11 ... 26)).map { "v\($0)" })
  }

  func testAPictureAlreadyShowingOrALiveOneIsNotInTheLandRow() {
    var list = catalog(count: 5, landings: [1: ["Booster Catch"], 2: ["Booster Catch"], 3: ["Booster Catch"]])
    list.videos[2].state = .live
    XCTAssertEqual(row(list, .land(.booster), showing: ["v1"]), ["v2"])
  }
}
