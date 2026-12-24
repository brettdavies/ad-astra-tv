@testable import AdAstraCore
import XCTest

final class LaunchWordsTests: XCTestCase {
  private let plain = LaunchWords()
  private let sites: [LandingSite?] = [nil] + LandingSite.allCases.map(\.self)

  private func terms(_ site: LandingSite? = nil) -> LaunchWords { LaunchWords(usesTerms: true, landingSite: site) }

  func testTheTermsAreOffAndTheSiteIsUnknownByDefault() {
    XCTAssertEqual(plain, LaunchWords(usesTerms: false, landingSite: nil))
  }

  func testPlannedEventsKeepTheirTitleWithTheTermsOffWhateverTheSite() {
    for site in sites {
      let words = LaunchWords(usesTerms: false, landingSite: site)
      for title in ["Booster Landing", "Ship Engine Cutoff", "Max Q", "Booster Catch"] {
        XCTAssertEqual(words.eventName(title), title)
      }
    }
  }

  func testABoosterLandingTakesItsTermFromTheLandingSite() {
    XCTAssertEqual(terms(.droneShip).eventName("Booster Landing"), "ASDS Landing")
    XCTAssertEqual(terms(.land).eventName("Booster Landing"), "RTLS Landing")
  }

  func testShipEngineCutoffIsSECOWhateverTheSite() {
    for site in sites { XCTAssertEqual(terms(site).eventName("Ship Engine Cutoff"), "SECO") }
  }

  func testATitleIsOnlyChangedWhenItEqualsOneInTheTableLetterForLetter() {
    let unchanged = [
      "booster landing", "Booster Landing 2", "Booster Landing ", " Booster Landing", "Payload Deploy", "Hot-staging",
      "Ship Engine Cutoff 2", "ship engine cutoff", "Booster Catch", "Max Q",
    ]
    for site in sites {
      for title in unchanged { XCTAssertEqual(terms(site).eventName(title), title, "\(title) \(String(describing: site))") }
    }
  }

  func testABoosterLandingWithNoSiteOrATowerKeepsItsName() {
    XCTAssertEqual(terms(nil).eventName("Booster Landing"), "Booster Landing")
    XCTAssertEqual(terms(.tower).eventName("Booster Landing"), "Booster Landing")
  }

  private struct Row {
    let title: String
    let outcome: EventOutcome
    let off: String
    let on: String

    init(_ title: String, _ outcome: EventOutcome, _ off: String, _ on: String) {
      self.title = title
      self.outcome = outcome
      self.off = off
      self.on = on
    }
  }

  private let rows = [
    Row("Booster Landing", .aborted, "Landing Called Off", "Landing Abort"),
    Row("Ship Landing", .aborted, "Landing Called Off", "Landing Abort"),
    Row("Booster Splashdown", .aborted, "Landing Called Off", "Landing Abort"),
    Row("Ship Splashdown", .aborted, "Landing Called Off", "Landing Abort"),
    Row("Booster Catch", .aborted, "Catch Called Off", "Catch Abort"),
    Row("Ship Catch", .aborted, "Catch Called Off", "Catch Abort"),
    Row("Booster Landing", .lost, "Booster Lost", "Booster RUD"),
    Row("Booster Catch", .lost, "Booster Lost", "Booster RUD"),
    Row("Booster Splashdown", .lost, "Booster Lost", "Booster RUD"),
    Row("Ship Landing", .lost, "Ship Lost", "Ship RUD"),
    Row("Ship Catch", .lost, "Ship Lost", "Ship RUD"),
    Row("Ship Splashdown", .lost, "Ship Lost", "Ship RUD"),
  ]

  func testEveryOutcomeIsNamedOffAndOn() {
    for row in rows {
      XCTAssertEqual(plain.outcomeName(row.outcome, for: row.title), row.off, "\(row.title) \(row.outcome)")
      XCTAssertEqual(terms().outcomeName(row.outcome, for: row.title), row.on, "\(row.title) \(row.outcome)")
    }
  }

  func testAnOutcomeOnAnyOtherTitleHasNoName() {
    let others = [
      "Max Q", "Payload Deploy", "Hot-staging", "booster landing", "Booster Landing 2", "Booster Landing ",
      "Booster Touchdown", "Ship Engine Cutoff", "Landing", "Booster", "Starship Catch",
    ]
    for title in others {
      for outcome in [EventOutcome.aborted, .lost] {
        XCTAssertNil(plain.outcomeName(outcome, for: title), title)
        XCTAssertNil(terms(.droneShip).outcomeName(outcome, for: title), title)
      }
    }
  }

  func testNoNameIsOverThirtyTwoCharacters() {
    var names = rows.flatMap { [$0.off, $0.on] }
    for site in sites {
      names += ["Booster Landing", "Ship Engine Cutoff"].map { terms(site).eventName($0) }
    }
    names += [plain.scrubbed, terms().scrubbed, plain.liftoffHeading, terms().liftoffHeading]
    for name in names { XCTAssertLessThanOrEqual(name.unicodeScalars.count, 32, name) }
  }

  func testTheLaunchLinesOffAndOn() {
    XCTAssertEqual(plain.liftoffIn("4:10"), "Liftoff in 4:10")
    XCTAssertEqual(terms().liftoffIn("4:10"), "T-4:10")
    XCTAssertEqual(plain.liftoffHeading, "Liftoff in")
    XCTAssertEqual(terms().liftoffHeading, "T-minus")
    XCTAssertEqual(plain.scrubbed, "Launch called off")
    XCTAssertEqual(terms().scrubbed, "Launch scrubbed")
    XCTAssertEqual(plain.spokenLiftoffIn("4 minutes 10 seconds"), "Liftoff in 4 minutes 10 seconds")
    XCTAssertEqual(terms().spokenLiftoffIn("4 days"), "T minus 4 days")
  }
}
