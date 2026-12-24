@testable import AdAstraCore
import XCTest

final class LaunchClockTests: XCTestCase {
  func testTheLaunchClockShowsMinutesAndSeconds() {
    XCTAssertEqual(LaunchClock.text(392), "T+6:32")
    XCTAssertEqual(LaunchClock.text(-30), "T-0:30")
    XCTAssertEqual(LaunchClock.text(0), "T+0:00")
    XCTAssertEqual(LaunchClock.text(59), "T+0:59")
    XCTAssertEqual(LaunchClock.text(60), "T+1:00")
  }

  func testTheLaunchClockShowsHoursOnlyFromOneHour() {
    XCTAssertEqual(LaunchClock.text(81129), "T+22:32:09")
    XCTAssertEqual(LaunchClock.text(3600), "T+1:00:00")
    XCTAssertEqual(LaunchClock.text(3599), "T+59:59")
    XCTAssertEqual(LaunchClock.text(-3661), "T-1:01:01")
  }

  func testTheLaunchClockDropsFractionsTowardZero() {
    XCTAssertEqual(LaunchClock.text(392.9), "T+6:32")
    XCTAssertEqual(LaunchClock.text(-29.5), "T-0:29")
    XCTAssertEqual(LaunchClock.text(-0.5), "T-0:00")
  }

  func testTheTimeLeftRoundsUpSoItNeverShowsZeroBeforeLiftoff() {
    XCTAssertEqual(LaunchClock.remaining(250), "4:10")
    XCTAssertEqual(LaunchClock.remaining(250.2), "4:11")
    XCTAssertEqual(LaunchClock.remaining(20), "0:20")
    XCTAssertEqual(LaunchClock.remaining(0.2), "0:01")
    XCTAssertEqual(LaunchClock.remaining(3725), "1:02:05")
    XCTAssertEqual(LaunchClock.remaining(0), "0:00")
    XCTAssertEqual(LaunchClock.remaining(-5), "0:00")
  }

  func testValuesThatAreNotNumbersOrAreHugeDoNotCrash() {
    XCTAssertEqual(LaunchClock.text(.nan), "T+0:00")
    XCTAssertEqual(LaunchClock.remaining(.infinity), "0:00")
    XCTAssertFalse(LaunchClock.text(1e30).isEmpty)
    XCTAssertFalse(LaunchClock.remaining(1e30).isEmpty)
    XCTAssertFalse(LaunchClock.spoken(-1e30).isEmpty)
  }

  func testTheSpokenTimeLeftNamesEachUnit() {
    XCTAssertEqual(LaunchClock.spokenRemaining(250), "Liftoff in 4 minutes 10 seconds")
    XCTAssertEqual(LaunchClock.spokenRemaining(60), "Liftoff in 1 minute")
    XCTAssertEqual(LaunchClock.spokenRemaining(61), "Liftoff in 1 minute 1 second")
    XCTAssertEqual(LaunchClock.spokenRemaining(1), "Liftoff in 1 second")
    XCTAssertEqual(LaunchClock.spokenRemaining(3600), "Liftoff in 1 hour")
    XCTAssertEqual(LaunchClock.spokenRemaining(7325), "Liftoff in 2 hours 2 minutes 5 seconds")
    XCTAssertEqual(LaunchClock.spokenRemaining(0), "Liftoff in 0 seconds")
  }

  func testTheSpokenTimeLeftFollowsTheTerms() {
    XCTAssertEqual(LaunchClock.spokenRemaining(250, words: LaunchWords(usesTerms: true)), "T minus 4 minutes 10 seconds")
    XCTAssertEqual(LaunchClock.spokenRemaining(250, words: LaunchWords()), "Liftoff in 4 minutes 10 seconds")
  }

  func testTheSpokenClockSaysBeforeOrAfterLiftoff() {
    XCTAssertEqual(LaunchClock.spoken(389), "6 minutes 29 seconds after liftoff")
    XCTAssertEqual(LaunchClock.spoken(-30), "30 seconds before liftoff")
    XCTAssertEqual(LaunchClock.spoken(0), "at liftoff")
    XCTAssertEqual(LaunchClock.spoken(3661), "1 hour 1 minute 1 second after liftoff")
    XCTAssertEqual(LaunchClock.spoken(81129), "22 hours 32 minutes 9 seconds after liftoff")
  }

  func testTheLandingClockCountsDownThenShowsLandingForFiveSecondsThenCountsUp() {
    XCTAssertEqual(LaunchClock.landingText(-24), "Landing in 0:24")
    XCTAssertEqual(LaunchClock.landingText(-0.5), "Landing in 0:01")
    XCTAssertEqual(LaunchClock.landingText(-24.2), "Landing in 0:25")
    XCTAssertEqual(LaunchClock.landingText(0), "Landing")
    XCTAssertEqual(LaunchClock.landingText(4.9), "Landing")
    XCTAssertEqual(LaunchClock.landingText(5), "0:05 after landing")
    XCTAssertEqual(LaunchClock.landingText(12), "0:12 after landing")
    XCTAssertEqual(LaunchClock.landingText(59.9), "0:59 after landing")
  }

  func testTheLandingCountdownKeepsAWholeSecondForAFewHundredthsShortOfIt() {
    XCTAssertEqual(LaunchClock.landingText(-60.00001), "Landing in 1:00")
    XCTAssertEqual(LaunchClock.landingText(-10.04), "Landing in 0:10")
    XCTAssertEqual(LaunchClock.landingText(-0.01), "Landing in 0:01")
    XCTAssertEqual(LaunchClock.landingText(-24.06), "Landing in 0:25")
    XCTAssertEqual(LaunchClock.landingSpoken(-60.00001), "Landing in 1 minute")
    XCTAssertEqual(LaunchClock.landingSpoken(-10.04), "Landing in 10 seconds")
    XCTAssertEqual(LaunchClock.landingSpoken(-0.01), "Landing in 1 second")
  }

  func testTheLandingClockWritesHoursAsTheLaunchClockDoes() {
    XCTAssertEqual(LaunchClock.landingText(3600), "1:00:00 after landing")
    XCTAssertEqual(LaunchClock.landingText(81129), "22:32:09 after landing")
    XCTAssertEqual(LaunchClock.landingText(-3600), "Landing in 1:00:00")
    XCTAssertEqual(LaunchClock.landingText(-3661), "Landing in 1:01:01")
  }

  func testTheLandingClockIsSpokenInWordsAndNeverSaysT() {
    XCTAssertEqual(LaunchClock.landingSpoken(-24), "Landing in 24 seconds")
    XCTAssertEqual(LaunchClock.landingSpoken(-0.5), "Landing in 1 second")
    XCTAssertEqual(LaunchClock.landingSpoken(0), "Landing")
    XCTAssertEqual(LaunchClock.landingSpoken(4.9), "Landing")
    XCTAssertEqual(LaunchClock.landingSpoken(12), "12 seconds after landing")
    XCTAssertEqual(LaunchClock.landingSpoken(3600), "1 hour after landing")
    XCTAssertEqual(LaunchClock.landingSpoken(3661), "1 hour 1 minute 1 second after landing")
    XCTAssertEqual(LaunchClock.landingSpoken(-3600), "Landing in 1 hour")
    for seconds in [-24, -0.5, 0, 12, 3600] as [Double] {
      XCTAssertFalse(LaunchClock.landingText(seconds).contains("T-"))
      XCTAssertFalse(LaunchClock.landingText(seconds).contains("T+"))
    }
  }

  func testTheLandingClockDoesNotCrashOnValuesThatAreNotNumbersOrAreHuge() {
    XCTAssertEqual(LaunchClock.landingText(.nan), "Landing")
    XCTAssertEqual(LaunchClock.landingSpoken(.nan), "Landing")
    XCTAssertFalse(LaunchClock.landingText(1e30).isEmpty)
    XCTAssertFalse(LaunchClock.landingText(-1e30).isEmpty)
    XCTAssertFalse(LaunchClock.landingSpoken(-1e30).isEmpty)
  }
}
