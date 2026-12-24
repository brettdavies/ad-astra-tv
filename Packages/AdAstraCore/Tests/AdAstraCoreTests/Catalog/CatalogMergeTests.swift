@testable import AdAstraCore
import XCTest

final class CatalogMergeTests: XCTestCase {
  private func video(_ id: String, title: String? = nil, state: BroadcastState? = .ended) -> Video {
    Video(
      id: id, kind: .broadcast, title: title ?? "Title \(id)", description: "A guest line.",
      date: Date(timeIntervalSince1970: 1_700_000_000), state: state,
      streamURL: URL(string: "https://video.example/\(id).m3u8"), durationSeconds: 60
    )
  }

  private func catalog(
    _ videos: [Video], launches: [LaunchEntry] = [], history: URL? = nil, refresh: Int = 60, at time: TimeInterval = 1_800_000_000
  ) -> Catalog {
    Catalog(
      generatedAt: Date(timeIntervalSince1970: time), refreshSeconds: refresh, videos: videos,
      launches: launches, history: history
    )
  }

  func testWithoutAHistoryTheFirstListIsReturnedAsItIs() {
    let list = catalog([video("a")])
    XCTAssertEqual(CatalogMerge.merged(list, nil), list)
  }

  func testTheFirstListsEntriesComeFirstThenTheHistorysEntriesItLacks() {
    let merged = CatalogMerge.merged(catalog([video("a"), video("b")]), catalog([video("c"), video("b"), video("d")]))
    XCTAssertEqual(merged.videos.map(\.id), ["a", "b", "c", "d"])
  }

  func testAVideoInBothListsKeepsTheFirstListsWholeEntryEvenWhereItLacksAFieldTheHistoryHas() {
    var recent = video("a", title: "Corrected")
    recent.durationSeconds = nil
    recent.streamURL = nil
    var old = video("a", title: "Original")
    old.shortTitle = "Short"
    old.momentsURL = URL(string: "https://data.example.org/v1/videos/a/moments.json")
    let merged = CatalogMerge.merged(catalog([recent]), catalog([old]))
    XCTAssertEqual(merged.videos, [recent])
    XCTAssertNil(merged.videos[0].shortTitle)
    XCTAssertNil(merged.videos[0].momentsURL)
  }

  func testALaunchInBothListsKeepsTheFirstListsWholeEntry() {
    let recent = LaunchEntry(id: "l1", title: "Corrected")
    let old = LaunchEntry(
      id: "l1", title: "Original", shortTitle: "Short", url: URL(string: "https://data.example.org/v1/launches/l1.json"),
      plannedLiftoffAt: Date(timeIntervalSince1970: 1_700_000_000), plannedPrecision: .minute
    )
    let extra = LaunchEntry(id: "l2", title: "Old")
    let merged = CatalogMerge.merged(catalog([], launches: [recent]), catalog([], launches: [old, extra]))
    XCTAssertEqual(merged.launches, [recent, extra])
  }

  func testALaunchOnlyInTheHistoryKeepsBothFields() {
    let old = LaunchEntry(id: "l1", title: "Old", rocket: .starship, landingSite: .tower)
    let merged = CatalogMerge.merged(catalog([], launches: []), catalog([], launches: [old]))
    XCTAssertEqual(merged.launches.map(\.rocket), [.starship])
    XCTAssertEqual(merged.launches.map(\.landingSite), [.tower])
  }

  func testALaunchInBothListsKeepsTheFirstListsFieldsAlsoWhereOnlyTheHistoryHasThem() {
    let recent = LaunchEntry(id: "l1", title: "Recent", rocket: .falcon9)
    let bare = LaunchEntry(id: "l2", title: "Bare")
    let old = LaunchEntry(id: "l1", title: "Old", rocket: .starship, landingSite: .tower)
    let oldBare = LaunchEntry(id: "l2", title: "Old", rocket: .falconHeavy, landingSite: .land)
    let merged = CatalogMerge.merged(catalog([], launches: [recent, bare]), catalog([], launches: [old, oldBare]))
    XCTAssertEqual(merged.launches, [recent, bare])
    XCTAssertEqual(merged.launches.map(\.rocket), [.falcon9, nil])
    XCTAssertEqual(merged.launches.map(\.landingSite), [nil, nil])
  }

  func testAHistoryLaunchPlannedAfterTheFirstListsTimeIsIgnoredWhileTheFirstListsOwnFutureLaunchStays() {
    let ahead = Date(timeIntervalSince1970: 1_800_003_600)
    let next = LaunchEntry(id: "next", title: "Next", plannedLiftoffAt: ahead, plannedPrecision: .minute)
    let flown = LaunchEntry(id: "flown", title: "Flown", plannedLiftoffAt: Date(timeIntervalSince1970: 1_799_996_400))
    let undated = LaunchEntry(id: "undated", title: "Undated")
    let notYet = LaunchEntry(id: "not-yet", title: "Not yet", plannedLiftoffAt: ahead, plannedPrecision: .minute)
    let merged = CatalogMerge.merged(catalog([], launches: [next]), catalog([], launches: [notYet, flown, undated]))
    XCTAssertEqual(merged.launches, [next, flown, undated])
  }

  func testALiveOrUpcomingVideoInAHistoryIsIgnored() {
    let merged = CatalogMerge.merged(
      catalog([video("a")]),
      catalog([video("live", state: .live), video("soon", state: .upcoming), video("old"), video("film", state: nil)])
    )
    XCTAssertEqual(merged.videos.map(\.id), ["a", "old", "film"])
  }

  func testAVideoTheFirstListHasLiveWinsOverTheHistorysFinishedCopy() {
    let merged = CatalogMerge.merged(catalog([video("a", state: .live)]), catalog([video("a")]))
    XCTAssertEqual(merged.videos.map(\.state), [.live])
  }

  func testTheTimeTheRefreshIntervalAndTheHistoryAddressComeFromTheFirstList() {
    let address = URL(string: "https://data.example.org/v1/history/h1.json")
    let other = catalog([], history: URL(string: "https://data.example.org/v1/history/h2.json"), refresh: 5, at: 1_700_000_000)
    let list = catalog([video("a")], history: address)
    let merged = CatalogMerge.merged(list, other)
    XCTAssertEqual(merged.history, address)
    XCTAssertEqual(merged.refreshSeconds, 60)
    XCTAssertEqual(merged.generatedAt, list.generatedAt)
  }

  func testLandingsComeWithTheEntryThatWinsAndWithAnEntryOnlyTheHistoryHas() {
    let recent = LaunchEntry(id: "l1", title: "Recent", landings: ["Booster Landing"])
    let bare = LaunchEntry(id: "l2", title: "Bare")
    let old = LaunchEntry(id: "l1", title: "Old", landings: ["Booster Catch", "Ship Catch"])
    let oldBare = LaunchEntry(id: "l2", title: "Old", landings: ["Booster Catch"])
    let onlyOld = LaunchEntry(id: "l3", title: "Older", landings: ["Ship Splashdown"])
    let merged = CatalogMerge.merged(catalog([], launches: [recent, bare]), catalog([], launches: [old, oldBare, onlyOld]))
    XCTAssertEqual(merged.launches.map(\.landings), [["Booster Landing"], [], ["Ship Splashdown"]])
  }
}
