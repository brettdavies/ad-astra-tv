@testable import AdAstraCore
import XCTest

final class TroubleRulesTests: XCTestCase {
  private let now = ManifestBuilder.date("2026-12-23T20:00:00Z")
  private let stream = URL(string: "https://example.com/a.m3u8")!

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

  private func notice(_ state: CatalogState) -> TroubleNotice? {
    TroubleRules.notice(for: state, now: now)
  }

  func testOfflineWithASavedCopyDimsTheStillsAndOffersTryAgain() {
    let shown = notice(.noConnection(catalog([video("a")])))

    XCTAssertEqual(shown?.title, "No Connection")
    XCTAssertEqual(shown?.message, "Videos will be ready to play when this Apple TV is back online.")
    XCTAssertEqual(shown?.button, .tryAgain)
    XCTAssertEqual(shown?.afterFailedTry, "Checked again. Still offline.")
    XCTAssertTrue(TroubleRules.dimsStills(in: .noConnection(catalog([video("a")]))))
  }

  func testOfflineWithNothingSavedSaysVideosWillAppear() {
    let shown = notice(.noConnection(nil))

    XCTAssertEqual(shown?.title, "No Connection")
    XCTAssertEqual(shown?.message, "Videos will appear when this Apple TV is back online.")
    XCTAssertEqual(shown?.button, .tryAgain)
    XCTAssertEqual(shown?.afterFailedTry, "Checked again. Still offline.")
    XCTAssertFalse(TroubleRules.dimsStills(in: .noConnection(nil)))
  }

  func testServerTroubleWithNothingSavedSaysVideosArentAvailable() {
    let shown = notice(.unavailable)

    XCTAssertEqual(shown?.title, "Videos aren't available right now.")
    XCTAssertNil(shown?.message)
    XCTAssertEqual(shown?.button, .tryAgain)
    XCTAssertEqual(shown?.afterFailedTry, "Checked again. Still unavailable.")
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

  func testAnEmptyLibrarySaysSoAndOffersTryAgain() {
    let empty = notice(ready([]))
    XCTAssertEqual(empty?.title, "No Videos Yet")
    XCTAssertEqual(empty?.button, .tryAgain)
    XCTAssertEqual(empty?.afterFailedTry, "Checked again. Still empty.")
    XCTAssertEqual(notice(.ready(catalog([]), .saved))?.afterFailedTry, "Couldn't check. Try again.")
  }

  func testOfflineOutranksAnEmptyList() {
    XCTAssertEqual(notice(.noConnection(catalog([])))?.title, "No Connection")
  }

  private func ready(_ videos: [Video]) -> CatalogState {
    .ready(catalog(videos), .fresh)
  }
}
