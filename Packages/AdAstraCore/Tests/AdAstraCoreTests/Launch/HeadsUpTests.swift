@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

final class HeadsUpTests: XCTestCase {
  private let now = Fixture.date("2026-12-23T20:00:00Z")

  private func scheduled(
    planned secondsAhead: Double, picture behind: Double = 0, checked secondsAgo: Double = 5,
    precision: PlannedPrecision = .minute
  ) -> String? {
    let file = Fixture.scheduled(
      planned: now.addingTimeInterval(secondsAhead), generated: now.addingTimeInterval(-1),
      checked: now.addingTimeInterval(-secondsAgo), precision: precision
    )
    return HeadsUp.label(file: file, pictureDate: now.addingTimeInterval(-behind), now: now)
  }

  func testPlannedLiftoffInFourTenReadsLiftoffInFourTen() {
    XCTAssertEqual(scheduled(planned: 250), "Liftoff in 4:10")
  }

  func testTheClockMustHaveBeenCheckedUnderThirtySecondsAgo() {
    XCTAssertEqual(scheduled(planned: 250, checked: 29.9), "Liftoff in 4:10")
    XCTAssertNil(scheduled(planned: 250, checked: 30))
    XCTAssertNil(scheduled(planned: 250, checked: 31))
    XCTAssertEqual(scheduled(planned: 250, checked: -4), "Liftoff in 4:10")
  }

  func testATVClockFortyFiveSecondsOffStillGivesTheRightLabelOnceCorrected() {
    let file = Fixture.scheduled(
      planned: now.addingTimeInterval(250), generated: now.addingTimeInterval(-1), checked: now.addingTimeInterval(-5)
    )
    for offset in [-45.0, 45.0] {
      let manual = ManualTime(now: now.addingTimeInterval(offset))
      let clock = CorrectedTime(base: manual)
      if offset > 0 { XCTAssertNil(HeadsUp.label(file: file, pictureDate: now, now: manual.now)) }
      clock.observe(serverDate: now)
      XCTAssertEqual(HeadsUp.label(file: file, pictureDate: clock.now, now: clock.now), "Liftoff in 4:10")
    }
  }

  func testTheLastTwentySecondsReadComingUpAndAfterLiftoffTimeNothingShows() {
    XCTAssertEqual(scheduled(planned: 21), "Liftoff in 0:21")
    XCTAssertEqual(scheduled(planned: 20), "Liftoff coming up")
    XCTAssertEqual(scheduled(planned: 0), "Liftoff coming up")
    XCTAssertNil(scheduled(planned: -1))
  }

  func testOnlyTheLastFifteenMinutesShowACountdown() {
    XCTAssertEqual(scheduled(planned: 900), "Liftoff in 15:00")
    XCTAssertNil(scheduled(planned: 901))
    XCTAssertNil(scheduled(planned: 3600))
  }

  func testAViewerTwelveMinutesBehindSeesTheTimeForTheirPicture() {
    XCTAssertEqual(scheduled(planned: 120), "Liftoff in 2:00")
    XCTAssertEqual(scheduled(planned: 120, picture: 720), "Liftoff in 14:00")
    XCTAssertNil(scheduled(planned: 250, picture: 720))
  }

  func testAFractionOfASecondOnThePictureRoundsTheCountdownUp() {
    let file = Fixture.scheduled(
      planned: now.addingTimeInterval(250), generated: now.addingTimeInterval(-1), checked: now.addingTimeInterval(-5)
    )
    XCTAssertEqual(
      HeadsUp.label(file: file, pictureDate: now.addingTimeInterval(0.4), now: now), "Liftoff in 4:10"
    )
    XCTAssertEqual(
      HeadsUp.label(file: file, pictureDate: now.addingTimeInterval(-0.4), now: now), "Liftoff in 4:11"
    )
  }

  func testADateOnlyPlanHasNoCountdown() {
    XCTAssertNil(scheduled(planned: 250, precision: .day))
  }

  func testAHoldReadsCountdownOnHoldWithTheSameFreshness() {
    func hold(checked secondsAgo: Double) -> String? {
      let file = LaunchFile(
        id: "launch-a", generatedAt: now, status: .holding, clockCheckedAt: now.addingTimeInterval(-secondsAgo)
      )
      return HeadsUp.label(file: file, pictureDate: now, now: now)
    }
    XCTAssertEqual(hold(checked: 29.9), "Countdown on hold")
    XCTAssertNil(hold(checked: 30))
    XCTAssertNil(hold(checked: 31))
  }

  func testACallOffReadsLaunchCalledOffWhileTheFileIsUnderThirtySecondsOld() {
    func scrubbed(age: Double) -> String? {
      let file = LaunchFile(id: "launch-a", generatedAt: now.addingTimeInterval(-age), status: .scrubbed)
      return HeadsUp.label(file: file, pictureDate: now, now: now)
    }
    XCTAssertEqual(scrubbed(age: 29), "Launch called off")
    XCTAssertEqual(scrubbed(age: 29.9), "Launch called off")
    XCTAssertNil(scrubbed(age: 30))
    XCTAssertNil(scrubbed(age: 31))
  }

  private let sep = Fixture.event("Stage Separation", at: 140, kind: .stageSeparation)

  private func lifted(picture seconds: Double, age: Double = 5, events: [LaunchEvent]? = nil) -> String? {
    var file = Fixture.lifted(writtenAfter: 0, events: events ?? [sep])
    file.generatedAt = now.addingTimeInterval(-age)
    return HeadsUp.label(file: file, pictureDate: Fixture.liftoff.addingTimeInterval(seconds), now: now)
  }

  func testTheNextEventWithinFiveMinutesReadsInAboutNMinutes() {
    XCTAssertEqual(lifted(picture: 109), "Stage Separation in about 1 min")
    XCTAssertEqual(lifted(picture: 50), "Stage Separation in about 2 min")
    XCTAssertEqual(lifted(picture: 20), "Stage Separation in about 2 min")
    XCTAssertEqual(lifted(picture: 0), "Stage Separation in about 2 min")
  }

  func testMinutesRoundToTheNearestAndNeverShowZero() {
    XCTAssertEqual(lifted(picture: 140 - 89), "Stage Separation in about 1 min")
    XCTAssertEqual(lifted(picture: 140 - 90), "Stage Separation in about 2 min")
    XCTAssertEqual(lifted(picture: 140 - 31), "Stage Separation in about 1 min")
  }

  func testTheLastThirtySecondsReadComingUp() {
    XCTAssertEqual(lifted(picture: 110), "Stage Separation coming up")
    XCTAssertEqual(lifted(picture: 139.5), "Stage Separation coming up")
    XCTAssertNil(lifted(picture: 140))
    XCTAssertNil(lifted(picture: 141))
  }

  func testNothingShowsMoreThanFiveMinutesAhead() {
    let far = [Fixture.event("Deorbit", at: 1000)]
    XCTAssertEqual(lifted(picture: 700, events: far), "Deorbit in about 5 min")
    XCTAssertNil(lifted(picture: 699, events: far))
  }

  func testTheFileMustBeUnderTwoMinutesOldAfterLiftoff() {
    XCTAssertEqual(lifted(picture: 109, age: 119.9), "Stage Separation in about 1 min")
    XCTAssertNil(lifted(picture: 109, age: 120))
    XCTAssertNil(lifted(picture: 109, age: 121))
  }

  func testAPlannedLandingShowsBeforeItsTimeAndAnythingPastShowsNothing() {
    let landing = [Fixture.event("Booster Landing", at: 389, kind: .landCatch)]
    XCTAssertEqual(lifted(picture: 329, events: landing), "Booster Landing in about 1 min")
    XCTAssertNil(lifted(picture: 390, events: landing))
  }

  func testTheNextEventIsTheEarliestOneStillAheadOfThePicture() {
    let events = [Fixture.event("Max Q", at: 58), sep, Fixture.event("Fairing Separation", at: 178)]
    XCTAssertEqual(lifted(picture: 60, events: events), "Stage Separation in about 1 min")
    XCTAssertEqual(lifted(picture: 141, events: events), "Fairing Separation in about 1 min")
    XCTAssertNil(lifted(picture: 179, events: events))
  }

  func testAPictureFromBeforeLiftoffGetsNothingOnceLiftoffHasHappened() {
    XCTAssertNil(lifted(picture: -30, events: [Fixture.event("Max Q", at: 10)]))
    XCTAssertEqual(lifted(picture: 0, events: [Fixture.event("Max Q", at: 10)]), "Max Q coming up")
  }

  func testNoFileOrNoEventAheadGivesNothing() {
    XCTAssertNil(HeadsUp.label(file: nil, pictureDate: now, now: now))
    XCTAssertNil(lifted(picture: 109, events: []))
  }
}
