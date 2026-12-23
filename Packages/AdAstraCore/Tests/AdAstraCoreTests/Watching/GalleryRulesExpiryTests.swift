@testable import AdAstraCore
import XCTest

final class GalleryRulesExpiryTests: XCTestCase {
  private let now = ManifestBuilder.date("2026-12-23T20:00:00Z")
  private let stream = URL(string: "https://example.com/a.m3u8")!

  private func catalog(generatedAt: String, live: Bool = true) -> Catalog {
    let video = Video(
      id: "a", kind: .broadcast, title: "a", description: "", date: now,
      state: live ? .live : .ended, streamURL: stream
    )
    return Catalog(generatedAt: ManifestBuilder.date(generatedAt), refreshSeconds: 60, videos: [video], launches: [])
  }

  private func wait(_ generatedAt: String, live: Bool = true) -> Double? {
    GalleryRules.secondsUntilRowChanges(in: catalog(generatedAt: generatedAt, live: live), now: now)
  }

  func testACopyOneMinuteOldKeepsItsLiveEntryForNineMoreMinutes() {
    XCTAssertEqual(wait("2026-12-23T19:59:00Z"), 540)
  }

  func testNothingChangesByTimeAloneWithoutALiveEntry() {
    XCTAssertNil(wait("2026-12-23T19:59:00Z", live: false))
  }

  func testNothingChangesByTimeAloneOnceTheLiveEntryHasExpired() {
    XCTAssertNil(wait("2026-12-23T19:49:00Z"))
    XCTAssertNil(wait("2026-12-23T19:50:00Z"))
  }

  func testACopyDatedSlightlyAheadExpiresTenMinutesAfterItsStamp() {
    XCTAssertEqual(wait("2026-12-23T20:00:10Z"), 610)
  }

  func testACopyDatedFarAheadBecomesTrustedWhenItsStampIsThirtySecondsAway() {
    XCTAssertEqual(wait("2026-12-23T20:01:00Z"), 30)
  }

  func testTheRowLosesItsLiveEntryExactlyAtTheReportedTime() throws {
    let copy = catalog(generatedAt: "2026-12-23T19:59:00Z")
    let seconds = try XCTUnwrap(GalleryRules.secondsUntilRowChanges(in: copy, now: now))

    let before = GalleryRules.row(in: copy, filters: VideoFilters(), now: now.addingTimeInterval(seconds - 1))
    let after = GalleryRules.row(in: copy, filters: VideoFilters(), now: now.addingTimeInterval(seconds))

    XCTAssertEqual(before.map(\.id), ["a"])
    XCTAssertEqual(after.map(\.id), [])
  }

  func testTheRowGainsItsLiveEntryExactlyAtTheReportedTimeForACopyFarAhead() throws {
    let copy = catalog(generatedAt: "2026-12-23T20:01:00Z")
    let seconds = try XCTUnwrap(GalleryRules.secondsUntilRowChanges(in: copy, now: now))

    let before = GalleryRules.row(in: copy, filters: VideoFilters(), now: now.addingTimeInterval(seconds - 1))
    let after = GalleryRules.row(in: copy, filters: VideoFilters(), now: now.addingTimeInterval(seconds))

    XCTAssertEqual(before.map(\.id), [])
    XCTAssertEqual(after.map(\.id), ["a"])
  }
}
