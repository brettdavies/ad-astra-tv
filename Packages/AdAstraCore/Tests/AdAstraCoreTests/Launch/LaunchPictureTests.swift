@testable import AdAstraCore
import XCTest

final class LaunchPictureTests: XCTestCase {
  func testTheTurnIsItsOwnThenTheNewestOfEachPastLaunchOfTheSameRocketEightAtMost() {
    func launch(_ id: String, _ rocket: Rocket = .falcon9) -> LaunchEntry { LaunchEntry(id: id, title: id, rocket: rocket) }
    let past = (1 ... 9).map { "p\($0)" }
    let videos = [
      ShelfFixture.video("other", minutesAgo: 1, launch: "ship"), ShelfFixture.video("live", live: true, minutesAgo: 2, launch: "on"),
      ShelfFixture.video("soon", minutesAgo: -9, launch: "soon", state: .upcoming),
      ShelfFixture.video("bare", minutesAgo: 3, launch: "bare", pictures: false),
      ShelfFixture.video("p2-again", minutesAgo: 205, launch: "p2"),
    ] + past.enumerated().reversed().map { ShelfFixture.video($1, minutesAgo: Double($0 + 1) * 100, launch: $1) }
    let own = ShelfFixture.video("own", minutesAgo: -5, launch: "a", state: .upcoming)
    let launches = [launch("a"), launch("ship", .starship)] + (["on", "soon", "bare"] + past).map { launch($0) }

    let turn = LaunchPicture.turn(for: "a", in: ShelfFixture.catalog(videos + [own], launches: launches))
    XCTAssertEqual(turn.map(\.id), ["own", "p1", "p2", "p3", "p4", "p5", "p6", "p7"])
    let borrowed = LaunchPicture.turn(for: "a", in: ShelfFixture.catalog(videos, launches: launches))
    XCTAssertEqual(borrowed.map(\.id), ["p1", "p2", "p3", "p4", "p5", "p6", "p7", "p8"])
  }
}
