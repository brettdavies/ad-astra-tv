@testable import AdAstraCore
import XCTest

final class TwinLandingTests: XCTestCase {
  private func launch(_ rocket: Rocket, _ site: LandingSite) -> LaunchEntry {
    LaunchEntry(id: "launch-a", title: "Launch A", rocket: rocket, landingSite: site, landings: ["Booster Landing"])
  }

  func testTwoBoostersBackOnLandAreNamedAsTwins() {
    let twins = launch(.falconHeavy, .land)
    XCTAssertEqual(LaunchWords(usesTerms: false, launch: twins).eventName("Booster Landing"), "Twin Booster Landing")
    XCTAssertEqual(LaunchWords(usesTerms: true, launch: twins).eventName("Booster Landing"), "Twin RTLS Landing")
    XCTAssertEqual(LaunchWords(usesTerms: false, launch: twins).eventName("Max Q"), "Max Q")
    let single = launch(.falcon9, .land)
    XCTAssertEqual(LaunchWords(usesTerms: false, launch: single).eventName("Booster Landing"), "Booster Landing")
  }

  func testATwinLandingIsOfferedBesideSingleOnes() {
    XCTAssertTrue(LandingRules.offers(launch(.falconHeavy, .land), kind: .booster))
    XCTAssertTrue(LandingRules.offers(launch(.falcon9, .droneShip), kind: .booster))
  }
}
