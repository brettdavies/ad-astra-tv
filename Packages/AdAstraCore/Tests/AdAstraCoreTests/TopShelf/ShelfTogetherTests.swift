@testable import AdAstraCore
import XCTest

final class ShelfTogetherTests: XCTestCase {
  typealias Shelf = ShelfFixture

  private let next = Shelf.launch("next", at: "2026-12-23T20:02:00Z")

  private func together(_ catalog: Catalog) -> [ShelfItem] {
    Shelf.items(catalog).filter { $0.section == "Launch Together" }
  }

  func testTheTwoNewestOfTwoLaunchesMakeOneCardWithTheOlderOnesPicture() throws {
    let past = Shelf.past(4)
    let card = try XCTUnwrap(together(Shelf.catalog(past.videos, launches: past.launches)).first)
    XCTAssertEqual(card.identifier, "together-b1-b2")
    XCTAssertEqual(card.contextTitle, "Launch Together")
    XCTAssertEqual(card.title, "Launch p1 and Launch p2")
    XCTAssertEqual(card.fullImageURL, Shelf.link("\(Shelf.root)/b2-wide.jpg"))
    XCTAssertEqual(card.playLink, Shelf.link("adastratv://together/b1/b2"))
    XCTAssertEqual(card.moreInfoLink, Shelf.link("adastratv://together/b1/b2"))
    XCTAssertEqual(card.selectLink, card.playLink)
    XCTAssertNil(card.expiration)
  }

  func testTwoBroadcastsOfOneLaunchCountOnce() {
    let videos = [
      Shelf.video("x1", minutesAgo: 10, launch: "p1"), Shelf.video("x2", minutesAgo: 20, launch: "p1"),
      Shelf.video("y", minutesAgo: 30, launch: "p2"), Shelf.video("z", minutesAgo: 40, launch: "p3"),
    ]
    let launches = ["p1", "p2", "p3"].map { Shelf.flown($0) }
    XCTAssertEqual(together(Shelf.catalog(videos, launches: launches)).map(\.identifier), ["together-x1-y"])
    let reversed = Array(videos.reversed())
    XCTAssertEqual(together(Shelf.catalog(reversed, launches: launches)).map(\.identifier), ["together-x1-y"])
    let older = [videos[1], videos[0], videos[2], videos[3]]
    XCTAssertEqual(together(Shelf.catalog(older, launches: launches)).map(\.identifier), ["together-x1-y"])
  }

  func testNoPairWithOneLaunchOrWithoutAnAddressOrWithAPlannedLiftoff() {
    let one = [Shelf.video("a", minutesAgo: 10, launch: "p1"), Shelf.video("b", minutesAgo: 20, launch: "p1")]
    XCTAssertEqual(together(Shelf.catalog(one, launches: [Shelf.flown("p1")])), [])
    let two = [Shelf.video("a", minutesAgo: 10, launch: "p1"), Shelf.video("b", minutesAgo: 20, launch: "p2")]
    XCTAssertEqual(together(Shelf.catalog(two, launches: [Shelf.flown("p1"), Shelf.flown("p2", address: false)])), [])
    let scrubbed = Shelf.launch("p2", at: "2026-12-20T20:00:00Z")
    let planned = LaunchEntry(
      id: "p2", title: "Launch p2", url: Shelf.flown("p2").url, plannedLiftoffAt: scrubbed.plannedLiftoffAt,
      plannedPrecision: .minute
    )
    XCTAssertEqual(together(Shelf.catalog(two, launches: [Shelf.flown("p1"), planned])), [])
    XCTAssertEqual(together(Shelf.catalog(two, launches: [Shelf.flown("p1")])), [], "a launch missing from the list")
  }

  func testNoPairFromAPostedVideoOrABroadcastWithoutAStreamOrOneThatIsNotOver() {
    let launches = [Shelf.flown("p1"), Shelf.flown("p2")]
    let base = Shelf.video("a", minutesAgo: 10, launch: "p1")
    let others = [
      Shelf.video("posted", minutesAgo: 20, kind: .postedVideo, launch: "p2"),
      Shelf.video("nostream", minutesAgo: 20, launch: "p2", stream: false),
      Shelf.video("live", live: true, minutesAgo: 20, launch: "p2"),
      Shelf.video("later", minutesAgo: -20, launch: "p2", state: .upcoming),
    ]
    for other in others {
      XCTAssertEqual(together(Shelf.catalog([base, other], launches: launches)), [], other.id)
    }
  }

  func testTheTotalIsNeverOverSixAndTheFreePlaceIsNotFilledWithoutAPair() {
    let past = Shelf.past(6)
    let clips = (1 ... 6).map { Shelf.video("clip\($0)", minutesAgo: Double($0), kind: .postedVideo) }
    let live = (1 ... 6).map { Shelf.video("l\($0)", live: true, minutesAgo: Double($0 * 10)) }
    let coming = Shelf.video("coming", minutesAgo: -600, launch: "next", state: .upcoming)
    for liveCount in [0, 2, 6] {
      let videos = Array(live.prefix(liveCount)) + [coming] + past.videos + clips
      let withPair = Shelf.items(Shelf.catalog(videos, launches: [next] + past.launches))
      let withoutPair = Shelf.items(Shelf.catalog(videos, launches: [next]))
      XCTAssertEqual(withPair.count, 6, "\(liveCount) live, with a pair")
      XCTAssertEqual(withoutPair.count, 5, "\(liveCount) live, without a pair")
      XCTAssertEqual(withPair.filter { $0.identifier.hasPrefix("together-") }.count, 1)
    }
  }

  func testTheTitleUsesShortTitlesWhereThereAreAndCutsEachHalfAtFortyCharacters() throws {
    let videos = [Shelf.video("a", minutesAgo: 10, launch: "p1"), Shelf.video("b", minutesAgo: 20, launch: "p2")]
    let short = [Shelf.flown("p1", title: "Starship Flight 16 Mission", short: "Starship Flight 16"), Shelf.flown("p2", title: "LF-04 Mission")]
    XCTAssertEqual(together(Shelf.catalog(videos, launches: short)).first?.title, "Starship Flight 16 and LF-04 Mission")
    let long = [Shelf.flown("p1", title: String(repeating: "A", count: 100)), Shelf.flown("p2", title: String(repeating: "B", count: 100))]
    let title = try XCTUnwrap(together(Shelf.catalog(videos, launches: long)).first?.title)
    XCTAssertEqual(title, String(repeating: "A", count: 40) + " and " + String(repeating: "B", count: 40))
  }

  func testTheSameCardWhateverTheOrderOfTheList() {
    let past = Shelf.past(5)
    let forward = together(Shelf.catalog(past.videos, launches: past.launches))
    XCTAssertEqual(forward.count, 1)
    XCTAssertEqual(forward, together(Shelf.catalog(past.videos.reversed(), launches: past.launches.reversed())))
    XCTAssertEqual(forward, together(Shelf.catalog(past.videos.shuffled(), launches: past.launches.shuffled())))
  }

  func testAPairForTheLinkNeedsTwoDifferentLaunchesThatCanStart() {
    let past = Shelf.past(2)
    let catalog = Shelf.catalog(past.videos + [Shelf.video("b1again", launch: "p1")], launches: past.launches)
    let video = { (id: String) in catalog.videos.first { $0.id == id }! }
    XCTAssertTrue(TogetherPair.canPair(video("b1"), video("b2"), in: catalog))
    XCTAssertTrue(TogetherPair.canPair(video("b2"), video("b1"), in: catalog))
    XCTAssertFalse(TogetherPair.canPair(video("b1"), video("b1"), in: catalog), "the same video twice")
    XCTAssertFalse(TogetherPair.canPair(video("b1"), video("b1again"), in: catalog), "one launch twice")
    let live = Shelf.video("now", live: true, launch: "p2")
    XCTAssertFalse(TogetherPair.canPair(video("b1"), live, in: Shelf.catalog(past.videos + [live], launches: past.launches)))
    XCTAssertFalse(TogetherPair.canPair(video("b1"), video("b2"), in: Shelf.catalog(past.videos, launches: [past.launches[0]])))
  }

  func testTheCardSkipsANewerLaunchThatIsNotSignedOffAndALinkWithOneHasNoPair() {
    let past = Shelf.past(3)
    let launches = [Shelf.flown("p1", signed: false)] + past.launches.dropFirst()
    let catalog = Shelf.catalog(past.videos, launches: launches)
    XCTAssertEqual(together(catalog).map(\.identifier), ["together-b2-b3"])
    let video = { (id: String) in catalog.videos.first { $0.id == id }! }
    XCTAssertFalse(TogetherPair.canPair(video("b1"), video("b2"), in: catalog))
    XCTAssertFalse(TogetherPair.canPair(video("b2"), video("b1"), in: catalog))
    XCTAssertTrue(TogetherPair.canPair(video("b2"), video("b3"), in: catalog))
  }

  func testOnlyTheTwoNewestLaunchesFlownAreCalledTheMostRecent() throws {
    let past = Shelf.past(4)
    let summary = { (newer: Video, launches: [LaunchEntry]) in
      let launches = launches + past.launches.dropFirst()
      return try XCTUnwrap(self.together(Shelf.catalog([newer] + past.videos.dropFirst(), launches: launches)).first?.summary)
    }
    let mostRecent = "The two most recent launches, Launch p2 from "
    let calledOff = Shelf.launch("p1", at: "2026-12-24T20:00:00Z")
    XCTAssertTrue(try summary(past.videos[0], [calledOff]).hasPrefix(mostRecent))
    XCTAssertTrue(try summary(Shelf.video("clip", kind: .postedVideo), []).hasPrefix(mostRecent))
    XCTAssertTrue(try summary(Shelf.video("later", minutesAgo: -20, state: .upcoming), []).hasPrefix(mostRecent))
    let missesOne = "Two recent launches, Launch p2 from "
    XCTAssertTrue(try summary(past.videos[0], [Shelf.flown("p1", signed: false)]).hasPrefix(missesOne))
    XCTAssertTrue(try summary(Shelf.video("unknown"), []).hasPrefix(missesOne), "a broadcast that names no launch")
  }
}
