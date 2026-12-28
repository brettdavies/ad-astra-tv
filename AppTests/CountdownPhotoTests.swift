import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class CountdownPhotoTests: CountdownTestCase {
  private static let list = "\(Feed.root)/v1/photos.json"

  /// Launch "a" with the photos named, and a past launch of the same rocket with a still that loads.
  private func openPage(photos: [(id: String, url: String)], naming ids: [String]? = nil, then others: [[String: Any]] = []) async throws -> Bed {
    let bed = try await open([("a", 86000)])
    let entries = photos.map { id, url in
      ["id": id, "url": url, "credit": "Photo: Author \(id)", "takenMonth": "2024-09"]
        .merging(id == "unnamed" ? [:] : ["pictured": "Mission \(id)"]) { $1 }
    }
    let list = try JSONSerialization.data(withJSONObject: ["schemaVersion": 1, "photos": entries] as [String: Any])
    try bed.fixture.fetcher.reply(.file(list), for: XCTUnwrap(URL(string: Self.list)))
    let still = try Feed.video("past", minutesAgo: 1440, launchID: "past").merging(["images": ["wide": saved(.gray)]]) { $1 }
    let planned = Feed.plannedLaunch("a", at: Feed.now.addingTimeInterval(86000))
      .merging(["rocket": "falcon-9", "photos": ids ?? photos.map(\.id)]) { $1 }
    bed.fixture.publish([still], launches: [planned, ["id": "past", "title": "past", "rocket": "falcon-9"]] + others, photos: Self.list)
    await bed.fixture.refreshCatalog()
    return bed
  }

  private func due(in bed: Bed) -> String? { bed.countdown.turns.picture?.id }

  func testThePhotoFollowsTheClockAndGoesOnTheSameWayWithoutOne() async throws {
    let photos = try (0 ..< 4).map { try ("p\($0)", saved(.white)) }
    let bed = try await openPage(photos: photos)
    let planned = Feed.now.addingTimeInterval(86000)
    func byTheClock() -> String { "p\(Int(planned.timeIntervalSince(bed.fixture.clock) / 90) % 4)" }
    XCTAssertEqual(due(in: bed), byTheClock())
    for _ in 0 ..< 3 {
      await passATurn(in: bed)
      XCTAssertEqual(due(in: bed), byTheClock())
    }

    let turn = bed.countdown.turns.number
    await bed.fixture.refreshCatalog()
    XCTAssertEqual(bed.countdown.turns.number, turn, "a list with the same photos changed the picture")

    bed.fixture.serveFile("a", "holding", planned: planned)
    await bed.fixture.pass(60)
    XCTAssertNil(bed.countdown.clockTurn, "the clock still runs")
    let held = try XCTUnwrap(due(in: bed)?.last?.wholeNumberValue)
    await passATurn(in: bed)
    XCTAssertEqual(due(in: bed), "p\((held + 3) % 4)")
  }

  func testAfterALiftoffWithNoLivestreamThePhotosDontFollowTheNextLaunchsClock() async throws {
    let photos = try (0 ..< 4).map { try ("p\($0)", saved(.white)) }
    let bed = try await openPage(photos: photos, then: [Feed.plannedLaunch("b", at: Feed.now.addingTimeInterval(200_000))])
    bed.fixture.serveFile("a", "lifted-off")
    await bed.fixture.pass(60)
    XCTAssertEqual(bed.fixture.model.nextLaunch.launchID, "b")
    XCTAssertEqual(bed.fixture.model.screen.name, "countdown")
    XCTAssertNil(bed.countdown.clockTurn)
    let before = try XCTUnwrap(due(in: bed)?.last?.wholeNumberValue)
    await passATurn(in: bed)
    XCTAssertEqual(due(in: bed), "p\((before + 3) % 4)")
  }

  func testAPhotoThatLeavesTheListBeforeItLoadsGivesWayToAStill() throws {
    let address = try XCTUnwrap(URL(string: "\(Feed.root)/p.jpg"))
    let still = Video(id: "past", kind: .broadcast, title: "Past", description: "", date: Feed.now, state: .ended)
    var turns = CountdownTurns()
    turns.refresh(
      photos: [Photo(id: "p", url: address, credit: "Photo: Author")], stills: [still], shown: nil, at: Feed.now,
      isAvailable: { _ in true }
    )
    XCTAssertEqual(turns.picture?.id, "p")
    turns.refresh(photos: [], stills: [still], shown: .still(still), at: Feed.now, isAvailable: { $0 == "past" })
    XCTAssertEqual(turns.picture?.id, "past")
  }

  func testAStillStandsInOnlyWhileNoPhotoHasLoaded() async throws {
    let missing = ("missing", "\(Feed.root)/missing.png")
    let alone = try await openPage(photos: [missing], naming: ["unknown", "missing"])
    let page = try show(Page(countdown: alone.countdown))
    try await waitForTheFade()
    XCTAssertEqual(alone.countdown.shownPicture?.id, "past", "no still for photos that can't load")
    page.isHidden = true

    let bed = try await openPage(photos: [missing, ("good", saved(.white))])
    _ = try show(Page(countdown: bed.countdown))
    for _ in 0 ..< 2 {
      try await waitForTheFade()
      if bed.countdown.shownPicture?.id == "good" { break }
      await passATurn(in: bed)
    }
    XCTAssertEqual(bed.countdown.shownPicture?.id, "good")
    await passATurn(in: bed)
    try await waitForTheFade()
    XCTAssertEqual(due(in: bed), "missing")
    XCTAssertEqual(bed.countdown.shownPicture?.id, "good", "a photo that failed took the one on screen away")
  }

  func testEveryPhotoIsCreditedAndOnlyOneOfAKnownMissionIsNamed() async throws {
    let bed = try await openPage(photos: [("named", saved(.white)), ("unnamed", saved(.white))], naming: ["named", "unnamed", "named"])
    XCTAssertEqual(bed.countdown.pictureLines.map(\.line), ["Pictured: Mission named, September 2024"])
    XCTAssertEqual(bed.countdown.credits.map(\.line), ["Photo: Author named", "Photo: Author unnamed"])
  }
}
