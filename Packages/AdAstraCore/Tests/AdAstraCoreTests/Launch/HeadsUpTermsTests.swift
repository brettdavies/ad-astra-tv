@testable import AdAstraCore
import XCTest

final class HeadsUpTermsTests: XCTestCase {
  private let now = Fixture.date("2026-12-23T20:00:00Z")
  private let plain = LaunchWords()
  private let sites: [LandingSite?] = [nil] + LandingSite.allCases.map(\.self)

  private func terms(_ site: LandingSite? = nil) -> LaunchWords { LaunchWords(usesTerms: true, landingSite: site) }

  private func scheduled(planned secondsAhead: Double, words: LaunchWords) -> String? {
    let file = Fixture.scheduled(
      planned: now.addingTimeInterval(secondsAhead), generated: now.addingTimeInterval(-1),
      checked: now.addingTimeInterval(-5)
    )
    return HeadsUp.label(file: file, pictureDate: now, now: now, words: words)
  }

  private func lifted(_ events: [LaunchEvent], picture seconds: Double, words: LaunchWords) -> String? {
    var file = Fixture.lifted(writtenAfter: 0, events: events)
    file.generatedAt = now.addingTimeInterval(-5)
    return HeadsUp.label(
      file: file, pictureDate: Fixture.liftoff.addingTimeInterval(seconds), now: now, words: words
    )
  }

  func testTheCountdownReadsTMinusWithTheTermsOn() {
    XCTAssertEqual(scheduled(planned: 250, words: plain), "Liftoff in 4:10")
    XCTAssertEqual(scheduled(planned: 250, words: terms()), "T-4:10")
    XCTAssertEqual(scheduled(planned: 21, words: terms()), "T-0:21")
    XCTAssertEqual(scheduled(planned: 900, words: terms()), "T-15:00")
  }

  func testTheLastTwentySecondsAndAHoldKeepTheirWords() {
    XCTAssertEqual(scheduled(planned: 20, words: terms()), "Liftoff coming up")
    let hold = LaunchFile(id: "launch-a", generatedAt: now, status: .holding, clockCheckedAt: now)
    XCTAssertEqual(HeadsUp.label(file: hold, pictureDate: now, now: now, words: terms()), "Countdown on hold")
  }

  func testACallOffReadsLaunchScrubbedWithTheTermsOn() {
    let file = LaunchFile(id: "launch-a", generatedAt: now, status: .scrubbed)
    XCTAssertEqual(HeadsUp.label(file: file, pictureDate: now, now: now, words: plain), "Launch called off")
    XCTAssertEqual(HeadsUp.label(file: file, pictureDate: now, now: now, words: terms()), "Launch scrubbed")
  }

  func testAPlannedLandingAndAnEngineCutoffUseTheTermsOnTheirOwnSite() {
    let landing = [Fixture.event("Booster Landing", at: 389, kind: .landCatch)]
    XCTAssertEqual(lifted(landing, picture: 329, words: terms(.droneShip)), "ASDS Landing in about 1 min")
    XCTAssertEqual(lifted(landing, picture: 370, words: terms(.land)), "RTLS Landing coming up")
    XCTAssertEqual(lifted(landing, picture: 329, words: terms(.tower)), "Booster Landing in about 1 min")
    XCTAssertEqual(lifted(landing, picture: 329, words: terms(nil)), "Booster Landing in about 1 min")
    XCTAssertEqual(lifted(landing, picture: 329, words: LaunchWords(usesTerms: false, landingSite: .droneShip)), "Booster Landing in about 1 min")
    let cutoff = [Fixture.event("Ship Engine Cutoff", at: 489)]
    XCTAssertEqual(lifted(cutoff, picture: 470, words: terms()), "SECO coming up")
    XCTAssertEqual(lifted(cutoff, picture: 470, words: plain), "Ship Engine Cutoff coming up")
  }

  func testAnEventWithAnOutcomeReadsAsItDoesWithoutOneOffAndOn() {
    let titles = ["Booster Catch", "Ship Catch", "Booster Landing", "Booster Splashdown", "Ship Splashdown"]
    for title in titles {
      for outcome in [EventOutcome.aborted, .lost] {
        for site in sites {
          for words in [plain, terms(site)] {
            let with = [Fixture.event(title, at: 400, kind: .landCatch, outcome: outcome)]
            let without = [Fixture.event(title, at: 400, kind: .landCatch)]
            for picture in [100.0, 345, 380] {
              let label = lifted(with, picture: picture, words: words)
              XCTAssertEqual(label, lifted(without, picture: picture, words: words), "\(title) \(outcome)")
              XCTAssertNotNil(label)
            }
          }
        }
      }
    }
  }
}
