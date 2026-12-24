@testable import AdAstraCore
import XCTest

final class TogetherLandingWordsTests: XCTestCase {
  private typealias Land = LandingBuilder

  private func choices(_ ids: [String]) -> TogetherChoices { TogetherChoices(ids) }

  func testChangingToShipsKeepsLaunchesWithAShipAndDropsTheRest() {
    var chosen = choices(["b1", "s1", "b2", "s2"])
    let dropped = chosen.drop(notOffering: .ship, in: Land.catalog)
    XCTAssertEqual(dropped, 2)
    XCTAssertEqual(chosen.ids, ["s1", "s2"], "the order chosen stays")
  }

  func testChangingToBoostersKeepsLaunchesWithABoosterAndDropsTheRest() {
    var chosen = choices(["s2", "s1", "old"])
    XCTAssertEqual(chosen.drop(notOffering: .booster, in: Land.catalog), 1)
    XCTAssertEqual(chosen.ids, ["s1", "old"])
  }

  func testNothingDropsWhenEveryLaunchHasTheOtherKind() {
    var chosen = choices(["s1", "s2"])
    XCTAssertEqual(chosen.drop(notOffering: .ship, in: Land.catalog), 0)
    XCTAssertEqual(chosen.ids, ["s1", "s2"])
  }

  func testAnIDThatIsNotInTheCatalogIsLeftToTheDropThatChecksTheCatalog() {
    var chosen = choices(["gone", "b1"])
    XCTAssertEqual(chosen.drop(notOffering: .ship, in: Land.catalog), 1)
    XCTAssertEqual(chosen.ids, ["gone"])
    chosen.drop(missingFrom: Land.catalog, mode: .land(.ship))
    XCTAssertEqual(chosen.ids, [])
  }

  func testALandingModeDropsALaunchThatLostItsLandingFromTheList() {
    var chosen = choices(["b1", "s1"])
    chosen.drop(missingFrom: Land.lacking(.booster), mode: .land(.booster))
    XCTAssertEqual(chosen.ids, [])
    var launching = choices(["b1", "s1"])
    launching.drop(missingFrom: Land.lacking(.booster))
    XCTAssertEqual(launching.ids, ["b1", "s1"], "Launch Together does not read the field")
  }

  func testTheAnnouncementNamesHowManyWentAndTheKindTheyLack() {
    XCTAssertEqual(TogetherWords.removedAnnouncement(count: 1, kind: .ship), "1 launch removed, no ship landing.")
    XCTAssertEqual(TogetherWords.removedAnnouncement(count: 2, kind: .booster), "2 launches removed, no booster landing.")
    XCTAssertEqual(TogetherWords.removedAnnouncement(count: 4, kind: .ship), "4 launches removed, no ship landing.")
  }

  func testNothingIsSaidWhenNoneWasDropped() {
    XCTAssertNil(TogetherWords.removedAnnouncement(count: 0, kind: .ship))
  }

  func testTheKindMenuNamesBoosterLandingsAndShipLandings() {
    XCTAssertEqual(TogetherWords.kindTitle(.booster), "Booster Landings")
    XCTAssertEqual(TogetherWords.kindTitle(.ship), "Ship Landings")
  }

  func testTheLineUnderAStillNamesTheLandingAndTheDay() {
    let line = TogetherWords.landingLine(title: "Booster Catch", day: "December 21", words: LaunchWords())
    XCTAssertEqual(line.shown, "Booster Catch, December 21")
    XCTAssertEqual(line.spoken, "Booster Catch, December 21")
  }

  func testSpaceflightTermsChangeTheLandingAsInMoments() {
    let terms = LaunchWords(usesTerms: true, landingSite: .droneShip)
    let line = TogetherWords.landingLine(title: "Booster Landing", day: "May 22", words: terms)
    XCTAssertEqual(line.shown, "ASDS Landing, May 22")
    XCTAssertEqual(line.spoken, "drone ship Landing, May 22", "VoiceOver says the long form")
    let land = TogetherWords.landingLine(
      title: "Booster Landing", day: "May 22", words: LaunchWords(usesTerms: true, landingSite: .land)
    )
    XCTAssertEqual(land.shown, "RTLS Landing, May 22")
    XCTAssertEqual(land.spoken, "return to launch site Landing, May 22")
  }

  func testTermsLeaveACatchAlone() {
    let line = TogetherWords.landingLine(title: "Ship Catch", day: "July 24", words: LaunchWords(usesTerms: true))
    XCTAssertEqual(line.shown, "Ship Catch, July 24")
  }
}
