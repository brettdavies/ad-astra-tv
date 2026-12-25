@testable import AdAstraCore
import XCTest

final class GalleryRulesTests: XCTestCase {
  private let now = ManifestBuilder.date("2026-12-23T20:00:00Z")
  private let stream = URL(string: "https://example.com/a.m3u8")!

  private var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = Locale(identifier: "en_US")
    calendar.timeZone = TimeZone(identifier: "America/Chicago")!
    return calendar
  }

  private func video(
    _ id: String, _ kind: VideoKind = .broadcast, state: BroadcastState? = .ended,
    at date: String = "2026-12-01T10:00:00Z", duration: Int? = nil
  ) -> Video {
    Video(
      id: id, kind: kind, title: id, description: "", date: ManifestBuilder.date(date),
      state: kind == .postedVideo ? nil : state, streamURL: stream, durationSeconds: duration
    )
  }

  private func catalog(_ videos: [Video], generatedAt: String = "2026-12-23T19:59:00Z") -> Catalog {
    Catalog(generatedAt: ManifestBuilder.date(generatedAt), refreshSeconds: 60, videos: videos, launches: [])
  }

  private func recording(duration: Int?) -> Video {
    video("rec", duration: duration)
  }

  private func timeLeft(duration: Int?, place: Double?) -> String? {
    GalleryRules.timeLeft(of: recording(duration: duration), placeSeconds: place)
  }

  private func spoken(duration: Int?, place: Double?) -> String? {
    GalleryRules.spokenTimeLeft(of: recording(duration: duration), placeSeconds: place)
  }

  // MARK: - The row

  func testTwentyFiveVideosAndTwoLiveGiveTwentyStillsWithLiveFirst() {
    var videos = (1 ... 25).map { video("v\($0)", at: String(format: "2026-11-%02dT10:00:00Z", $0)) }
    videos.append(video("liveA", state: .live, at: "2026-11-02T10:00:00Z"))
    videos.append(video("liveB", state: .live, at: "2026-11-03T10:00:00Z"))

    let row = GalleryRules.row(in: catalog(videos), filters: VideoFilters(), now: now)

    XCTAssertEqual(row.count, 20)
    XCTAssertEqual(row.prefix(2).map(\.id), ["liveB", "liveA"])
    XCTAssertEqual(row.dropFirst(2).first?.id, "v25")
    XCTAssertEqual(row.last?.id, "v8")
  }

  func testBothFiltersOffWithOneLiveLeavesOnlyTheLiveStill() {
    let all = catalog([video("cast"), video("clip", .postedVideo), video("now", state: .live)])

    let row = GalleryRules.row(
      in: all, filters: VideoFilters(showsBroadcasts: false, showsVideos: false), now: now
    )

    XCTAssertEqual(row.map(\.id), ["now"])
  }

  func testALiveEntryDropsOutOfTheRowWithTimeAloneWhenItsCopyGrowsOld() {
    let all = catalog([video("now", state: .live), video("past")], generatedAt: "2026-12-23T19:59:00Z")

    let early = GalleryRules.row(in: all, filters: VideoFilters(), now: now)
    let late = GalleryRules.row(
      in: all, filters: VideoFilters(), now: now.addingTimeInterval(VideoList.liveEntryLifetime)
    )

    XCTAssertEqual(early.map(\.id), ["now", "past"])
    XCTAssertEqual(late.map(\.id), ["past"])
  }

  // MARK: - Time left

  func testEightyFourThousandTwoHundredEightySecondsAtSixtyThousandIsSixHoursFortyFiveMinutesLeft() {
    XCTAssertEqual(timeLeft(duration: 84280, place: 60000), "6 h 45 min left")
    XCTAssertEqual(spoken(duration: 84280, place: 60000), "6 hours 45 minutes left")
  }

  func testMinutesAreRoundedBeforeTheyAreSplitSoNoHourEverShowsSixtyMinutes() {
    XCTAssertEqual(timeLeft(duration: 3600, place: 1), "1 h left")
    XCTAssertEqual(timeLeft(duration: 7170 + 1, place: 1), "2 h left")
    XCTAssertEqual(timeLeft(duration: 7169 + 1, place: 1), "1 h 59 min left")
    XCTAssertEqual(timeLeft(duration: 5400, place: 10), "1 h 30 min left")
  }

  func testSingularAndPluralWordsInBothForms() {
    XCTAssertEqual(timeLeft(duration: 3661, place: 1), "1 h 1 min left")
    XCTAssertEqual(spoken(duration: 3661, place: 1), "1 hour 1 minute left")
    XCTAssertEqual(timeLeft(duration: 61, place: 1), "1 min left")
    XCTAssertEqual(spoken(duration: 61, place: 1), "1 minute left")
    XCTAssertEqual(timeLeft(duration: 1000, place: 940), "1 min left")
    XCTAssertEqual(timeLeft(duration: 11, place: 10), "1 sec left")
    XCTAssertEqual(spoken(duration: 11, place: 10), "1 second left")
    XCTAssertEqual(timeLeft(duration: 100, place: 52), "48 sec left")
    XCTAssertEqual(spoken(duration: 100, place: 52), "48 seconds left")
    XCTAssertEqual(spoken(duration: 7200 + 5, place: 5), "2 hours left")
  }

  func testNoTimeLeftWithoutALengthOrAPlaceOrAtTheEnd() {
    XCTAssertNil(timeLeft(duration: nil, place: 100))
    XCTAssertNil(timeLeft(duration: 0, place: 100))
    XCTAssertNil(timeLeft(duration: 600, place: nil))
    XCTAssertNil(timeLeft(duration: 600, place: 0))
    XCTAssertNil(timeLeft(duration: 600, place: 600))
    XCTAssertNil(timeLeft(duration: 600, place: 900))
    XCTAssertNil(timeLeft(duration: 600, place: .nan))
    XCTAssertNil(spoken(duration: 600, place: 600))
  }

  func testALiveVideoHasNoTimeLeft() {
    let live = video("now", state: .live, duration: 600)

    XCTAssertNil(GalleryRules.timeLeft(of: live, placeSeconds: 100))
  }

  func testProgressIsTheFractionWatchedAndNilWithoutAPlace() {
    let recording = recording(duration: 84280)

    XCTAssertEqual(try XCTUnwrap(GalleryRules.progress(of: recording, placeSeconds: 60000)), 0.7119, accuracy: 0.0001)
    XCTAssertNil(GalleryRules.progress(of: recording, placeSeconds: nil))
    XCTAssertNil(GalleryRules.progress(of: recording, placeSeconds: 0))
    XCTAssertNil(GalleryRules.progress(of: self.recording(duration: nil), placeSeconds: 10))
    XCTAssertEqual(GalleryRules.progress(of: recording, placeSeconds: 99999), 1)
    XCTAssertNil(GalleryRules.progress(of: video("now", state: .live, duration: 600), placeSeconds: 100))
  }

  // MARK: - Started

  func testALiveStillStartedTodayShowsOnlyTheTime() {
    let start = ManifestBuilder.date("2026-12-23T19:52:00Z")

    XCTAssertEqual(GalleryRules.started(start, now: now, calendar: calendar), "Started 1:52 PM")
  }

  func testALiveStillStartedOnAnotherDayNamesTheDay() {
    let start = ManifestBuilder.date("2026-12-21T20:27:00Z")

    XCTAssertEqual(GalleryRules.started(start, now: now, calendar: calendar), "Started Dec 21, 2:27 PM")
  }

  func testStartedFollowsTheViewersTimeZoneForTheDayAndTheClock() throws {
    var tokyo = calendar
    tokyo.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
    let start = ManifestBuilder.date("2026-12-23T14:52:00Z")

    XCTAssertEqual(GalleryRules.started(start, now: now, calendar: calendar), "Started 8:52 AM")
    XCTAssertEqual(GalleryRules.started(start, now: now, calendar: tokyo), "Started Dec 23, 11:52 PM")
  }

  // MARK: - Words under and around a still

  func testTheCaptionIsTheDayAndAPostedVideoSaysSoAndALiveOneSaysWhenItStarted() {
    let live = video("now", state: .live, at: "2026-12-23T19:52:00Z")

    XCTAssertEqual(GalleryRules.caption(for: live, now: now, calendar: calendar), "Started 1:52 PM")
    XCTAssertEqual(GalleryRules.caption(for: video("cast", at: "2026-12-21T20:27:00Z"), now: now, calendar: calendar), "December 21")
    XCTAssertEqual(
      GalleryRules.caption(for: video("clip", .postedVideo, at: "2026-12-23T20:00:00Z"), now: now, calendar: calendar),
      "Posted video, December 23"
    )
  }

  func testTheCaptionAddsTheYearOnlyWhenItIsNotThisYear() {
    let lastYear = "2025-12-21T20:27:00Z"

    XCTAssertEqual(GalleryRules.caption(for: video("cast", at: lastYear), now: now, calendar: calendar), "December 21, 2025")
    XCTAssertEqual(
      GalleryRules.caption(for: video("clip", .postedVideo, at: lastYear), now: now, calendar: calendar),
      "Posted video, December 21, 2025"
    )
    let newYearsEve = video("cast", at: "2026-01-01T03:00:00Z")
    XCTAssertEqual(
      GalleryRules.caption(for: newYearsEve, now: now, calendar: calendar), "December 31, 2025",
      "the day is read in the viewer's zone, where the video was still last year"
    )
  }

  func testTheSpokenLabelReadsTitleThenDayThenTimeLeft() {
    let live = video("now", state: .live)
    let cast = video("cast", at: "2026-12-19T20:27:00Z", duration: 84280)
    func label(_ video: Video, _ place: Double? = nil, when: String? = nil) -> String {
      GalleryRules.label(for: video, placeSeconds: place, now: now, calendar: calendar, when: when)
    }

    XCTAssertEqual(label(live), "now, live broadcast")
    XCTAssertEqual(label(cast, 60000), "cast, December 19, 6 hours 45 minutes left")
    XCTAssertEqual(label(cast), "cast, December 19")
    XCTAssertEqual(
      label(video("clip", .postedVideo, at: "2026-12-23T20:00:00Z", duration: 124)), "clip, posted video, December 23"
    )
    XCTAssertEqual(
      label(video("clip", .postedVideo, at: "2025-12-23T20:00:00Z")), "clip, posted video, December 23, 2025"
    )
  }

  func testAGivenPhraseTakesTheDaysPlaceInTheLabelAndTheTimeLeftStaysAtTheEnd() {
    let cast = video("cast", at: "2026-12-19T20:27:00Z", duration: 84280)

    XCTAssertEqual(
      GalleryRules.label(
        for: cast, placeSeconds: 60000, now: now, calendar: calendar, when: "Booster Catch, December 19"
      ),
      "cast, Booster Catch, December 19, 6 hours 45 minutes left"
    )
  }

  func testFactsAreDateLengthAndTimeLeft() {
    let cast = video("cast", at: "2026-12-21T20:27:00Z", duration: 84280)

    XCTAssertEqual(
      GalleryRules.facts(for: cast, placeSeconds: 60000, now: now, calendar: calendar),
      ["December 21, 2026", "23 h 25 min", "6 h 45 min left"]
    )
    XCTAssertEqual(
      GalleryRules.facts(for: cast, placeSeconds: nil, now: now, calendar: calendar),
      ["December 21, 2026", "23 h 25 min"]
    )
    XCTAssertEqual(
      GalleryRules.facts(for: video("bare", at: "2026-12-21T20:27:00Z"), placeSeconds: nil, now: now, calendar: calendar),
      ["December 21, 2026"]
    )
  }

  func testFactsForALiveVideoSayOnlyWhenItStarted() {
    let live = video("now", state: .live, at: "2026-12-23T19:52:00Z", duration: 600)

    XCTAssertEqual(
      GalleryRules.facts(for: live, placeSeconds: 100, now: now, calendar: calendar), ["Started 1:52 PM"]
    )
  }

  func testShortLengthsReadInSecondsThenMinutes() {
    func facts(_ seconds: Int) -> [String] {
      GalleryRules.facts(
        for: video("cast", at: "2026-12-21T20:27:00Z", duration: seconds), placeSeconds: nil, now: now,
        calendar: calendar
      )
    }

    XCTAssertEqual(facts(48).last, "48 sec")
    XCTAssertEqual(facts(124).last, "2 min")
    XCTAssertEqual(facts(3480).last, "58 min")
    XCTAssertEqual(facts(7200).last, "2 h")
  }
}
