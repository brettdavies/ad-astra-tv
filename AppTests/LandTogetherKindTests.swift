import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LandTogetherKindTests: XCTestCase {
  private let shipOnly = Flight(
    id: "f", leadIn: 900, hoursAgo: 5, events: [("Max Q", 58)], landings: [("Ship Splashdown", 3100)]
  )

  func testBoostersAreUsedWhenEveryPictureHasOne() async throws {
    let rig = try await TogetherRig.make(showing: [LandFlights.a, LandFlights.c], test: self)
    await rig.land()
    XCTAssertEqual(rig.together.mode, .land(.booster))
    XCTAssertEqual(rig.lastStart("a")?.seconds, rig.placeAtLanding("a", -60))
    XCTAssertEqual(rig.lastStart("c")?.seconds, rig.placeAtLanding("c", -60))
  }

  func testShipsAreUsedWhenOnlyShipsAreOnEveryPicture() async throws {
    let rig = try await TogetherRig.make(showing: [LandFlights.a, LandFlights.d], test: self)
    await rig.land()
    XCTAssertEqual(rig.together.mode, .land(.ship))
    XCTAssertEqual(rig.lastStart("a")?.seconds, rig.placeAtLanding("a", -60, .ship))
    XCTAssertEqual(rig.lastStart("d")?.seconds, rig.placeAtLanding("d", -60, .ship))
    XCTAssertEqual(rig.together.readout.text, "Landing in 1:00")
  }

  func testThereIsNoButtonWhenNeitherKindIsOnEveryPicture() async throws {
    let rig = try await TogetherRig.make(showing: [LandFlights.c, LandFlights.d], test: self)
    rig.model.openControls(.first)
    XCTAssertTrue(rig.model.controls.buttons.contains(.launchTogether))
    XCTAssertFalse(rig.model.controls.buttons.contains(.landTogether))
    await rig.perform(.landTogether)
    XCTAssertFalse(rig.together.isOn)
    XCTAssertEqual(rig.fake("c").starts.count, 0)
  }

  func testAPictureAddedLaterJoinsInTheKindInUseAndTheRowListsOnlyThatKind() async throws {
    let rig = try await TogetherRig.make(
      showing: [LandFlights.a, LandFlights.d], also: [shipOnly, LandFlights.e], test: self
    )
    await rig.land()
    XCTAssertEqual(rig.together.mode, .land(.ship))
    rig.model.openControls(.first)
    await rig.rig.tick(1)
    XCTAssertEqual(rig.model.controls.row.map(\.id), ["f"])
    try await rig.add(shipOnly)
    XCTAssertEqual(rig.together.mode, .land(.ship))
    XCTAssertEqual(rig.startsCount("f"), 1)
    XCTAssertEqual(rig.landingClock("f", .ship), rig.landingClock("a", .ship), accuracy: 3)
  }

  func testTheRowInBoosterModeHoldsBoosterLaunchesAndNoShipOnlyOne() async throws {
    let rig = try await TogetherRig.make(
      showing: [LandFlights.a, LandFlights.b], also: [LandFlights.e, shipOnly], test: self
    )
    await rig.land()
    rig.model.openControls(.first)
    await rig.rig.tick(1)
    XCTAssertEqual(rig.model.controls.row.map(\.id), ["e"])
  }

  func testTheRowForShipsReachesPastTheNewestTwentyLaunches() async throws {
    let newer = (1 ... 22).map {
      Flight(
        id: "n\($0)", leadIn: 600, hoursAgo: 1 + Double($0) / 100, events: [("Max Q", 58)],
        landings: [("Booster Landing", 503)]
      )
    }
    let older = Flight(
      id: "old", leadIn: 600, hoursAgo: 600, events: [("Max Q", 58)], landings: [("Ship Catch", 3200)]
    )
    let rig = try await TogetherRig.make(showing: [LandFlights.a, LandFlights.d], also: newer + [older], test: self)
    await rig.land()
    XCTAssertEqual(rig.together.mode, .land(.ship))
    rig.model.openControls(.first)
    await rig.rig.tick(1)
    XCTAssertEqual(rig.model.controls.row.map(\.id), ["old"])
  }

  func testWhereTheCatalogNamesNoLandingsTheLaunchFilesDecideTheRow() async throws {
    var flights = [LandFlights.e, shipOnly]
    for index in flights.indices { flights[index].listsLandings = false }
    var shown = [LandFlights.a, LandFlights.b]
    for index in shown.indices { shown[index].listsLandings = false }
    let rig = try await TogetherRig.make(showing: shown, also: flights, test: self)
    await rig.land()
    rig.model.openControls(.first)
    await rig.rig.tick(1)
    XCTAssertEqual(rig.model.controls.row.map(\.id), ["e"])
  }
}
