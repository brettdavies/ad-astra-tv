import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LandTogetherKindTests: XCTestCase {
  private let shipOnly = Flight(
    id: "f", leadIn: 900, hoursAgo: 5, events: [("Max Q", 58)], landings: [("Ship Splashdown", 3100)]
  )

  func testShipsAreUsedWhenOnlyShipsAreOnEveryPicture() async throws {
    let rig = try await TogetherRig.make(showing: [LandFlights.a, LandFlights.d], test: self)
    await rig.land()
    XCTAssertEqual(rig.together.mode, .land(.ship))
    XCTAssertEqual(rig.fake("a").position, rig.placeAtLanding("a", -60, .ship), accuracy: 0.001)
    XCTAssertEqual(rig.fake("d").position, rig.placeAtLanding("d", -60, .ship), accuracy: 0.001)
    XCTAssertEqual(rig.together.readout.text, "Landing in 1:00")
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
    XCTAssertTrue(rig.fake("f").wantsToPlay)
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
}
