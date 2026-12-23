@testable import AdAstraCore
import XCTest

final class TroubleRulesTests: XCTestCase {
  private let now = ManifestBuilder.date("2026-12-23T20:00:00Z")
  private let stream = URL(string: "https://example.com/a.m3u8")!
  private let allOn = VideoFilters()

  private func video(_ id: String, _ kind: VideoKind = .broadcast, state: BroadcastState? = .ended) -> Video {
    Video(
      id: id, kind: kind, title: id, description: "", date: ManifestBuilder.date("2026-12-01T10:00:00Z"),
      state: kind == .postedVideo ? nil : state, streamURL: stream
    )
  }

  private func catalog(_ videos: [Video]) -> Catalog {
    Catalog(
      generatedAt: ManifestBuilder.date("2026-12-23T19:59:00Z"), refreshSeconds: 60, videos: videos, launches: []
    )
  }

  private func notice(_ state: CatalogState, _ filters: VideoFilters? = nil) -> TroubleNotice? {
    TroubleRules.notice(for: state, filters: filters ?? allOn, now: now)
  }

  func testOfflineWithASavedCopyDimsTheStillsAndOffersTryAgain() {
    let shown = notice(.noConnection(catalog([video("a")])))

    XCTAssertEqual(shown?.title, "No Connection")
    XCTAssertEqual(shown?.message, "Videos will be ready to play when this Apple TV is back online.")
    XCTAssertEqual(shown?.button, .tryAgain)
    XCTAssertTrue(TroubleRules.dimsStills(in: .noConnection(catalog([video("a")]))))
  }

  func testOfflineWithNothingSavedSaysVideosWillAppear() {
    let shown = notice(.noConnection(nil))

    XCTAssertEqual(shown?.title, "No Connection")
    XCTAssertEqual(shown?.message, "Videos will appear when this Apple TV is back online.")
    XCTAssertEqual(shown?.button, .tryAgain)
    XCTAssertFalse(TroubleRules.dimsStills(in: .noConnection(nil)))
  }

  func testServerTroubleWithNothingSavedSaysVideosArentAvailable() {
    let shown = notice(.unavailable)

    XCTAssertEqual(shown, TroubleNotice(title: "Videos aren't available right now.", message: nil, button: .tryAgain))
  }

  func testServerTroubleWithASavedCopyLooksAsUsual() {
    let state = CatalogState.ready(catalog([video("a")]), .saved)

    XCTAssertNil(notice(state))
    XCTAssertFalse(TroubleRules.dimsStills(in: state))
  }

  func testAFreshListWithVideosAndTheWaitingStateHaveNoNotice() {
    XCTAssertNil(notice(.ready(catalog([video("a")]), .fresh)))
    XCTAssertNil(notice(.waiting))
    XCTAssertFalse(TroubleRules.dimsStills(in: .waiting))
  }

  func testNothingLeftWithABroadcastFilterOffNamesThatFilterAndOffersShowAll() {
    let state = CatalogState.ready(catalog([video("cast"), video("clip", .postedVideo)]), .fresh)
    let hidesBroadcasts = VideoFilters(showsBroadcasts: false, showsVideos: false)

    XCTAssertEqual(
      notice(state, hidesBroadcasts),
      TroubleNotice(title: "Nothing to Show", message: "Broadcasts and Videos are both turned off.", button: .showAll)
    )
    let onlyBroadcastsFiltered = ready([video("cast")])
    XCTAssertEqual(
      notice(onlyBroadcastsFiltered, VideoFilters(showsBroadcasts: false))?.message, "Broadcasts are turned off."
    )
    let onlyVideosFiltered = ready([video("clip", .postedVideo)])
    XCTAssertEqual(notice(onlyVideosFiltered, VideoFilters(showsVideos: false))?.message, "Videos are turned off.")
  }

  func testAFilterOffThatLeavesSomethingShowsNoNotice() {
    let state = ready([video("cast"), video("clip", .postedVideo)])

    XCTAssertNil(notice(state, VideoFilters(showsBroadcasts: false)))
  }

  func testAnEmptyLibraryWithBothFiltersOnSaysNothingYetAndHasNoButton() {
    XCTAssertEqual(
      notice(ready([])), TroubleNotice(title: "Nothing to show yet.", message: nil, button: nil)
    )
  }

  func testAnEmptyLibraryWithAFilterOffStillSaysNothingYetBecauseShowAllWouldShowNothing() {
    XCTAssertEqual(notice(ready([]), VideoFilters(showsVideos: false))?.title, "Nothing to show yet.")
    XCTAssertNil(notice(ready([]), VideoFilters(showsVideos: false))?.button)
  }

  func testALiveVideoShowsWhateverTheFiltersSay() {
    let state = ready([video("now", state: .live)])

    XCTAssertNil(notice(state, VideoFilters(showsBroadcasts: false, showsVideos: false)))
  }

  func testTheVideosTabLineNamesTheFiltersOnlyWhenBothAreOff() {
    XCTAssertEqual(TroubleRules.tabLine(filters: allOn), "Nothing to show yet.")
    XCTAssertEqual(TroubleRules.tabLine(filters: VideoFilters(showsVideos: false)), "Nothing to show yet.")
    XCTAssertEqual(
      TroubleRules.tabLine(filters: VideoFilters(showsBroadcasts: false, showsVideos: false)),
      "Broadcasts and Videos are both turned off."
    )
  }

  func testOfflineOutranksAnEmptyList() {
    XCTAssertEqual(notice(.noConnection(catalog([])))?.title, "No Connection")
  }

  private func ready(_ videos: [Video]) -> CatalogState {
    .ready(catalog(videos), .fresh)
  }
}
