import AdAstraCore
@testable import AdAstraTV
import XCTest

@MainActor
final class MissionWordsTests: XCTestCase {
  private func lines(_ launch: LaunchEntry, _ details: MissionDetails?) -> [String] {
    MissionFacts.list(launch: launch, details: details).map { "\($0.name): \($0.value)" }
  }

  func testTheButtonsFollowTheSavedPlaceAndTheShortVersion() {
    let defaults = UserDefaults(suiteName: name) ?? .standard
    defer { defaults.removePersistentDomain(forName: name) }
    let places = SavedPlaces(defaults: defaults)
    for (seconds, hasShortVersion, row) in [
      (59.0, false, [MissionButton.first, .multiview]), (60, false, [.first, .fromStart, .multiview]),
      (60, true, [.first, .fromStart, .shortVersion, .multiview]),
    ] {
      places.save(seconds, for: "a")
      let hasPlace = places.place(for: "a") != nil
      XCTAssertEqual(MissionButton.row(hasPlace: hasPlace, hasShortVersion: hasShortVersion), row, "\(seconds)")
    }
  }

  func testTheFactsAreTheApprovedWordsAndAMissingOneHasNoLine() {
    let falcon = LaunchEntry(id: "a", title: "A", rocket: .falcon9, landingSite: .droneShip)
    XCTAssertEqual(lines(falcon, nil), ["Rocket: Falcon 9", "Landing site: Drone Ship"])
    let details = MissionDetails(
      vehicle: .init(dragon: true), boosterSerial: "B1095", boosterFlight: 10, payload: "Four astronauts",
      launchSite: "Pad 40, Cape Canaveral, Florida", landingSite: "Landing Zone 40"
    )
    XCTAssertEqual(lines(falcon, details), [
      "Rocket: Falcon 9 and Dragon", "Booster: B1095, 10th flight", "Payload: Four astronauts",
      "Launch site: Pad 40, Cape Canaveral, Florida", "Landing site: Landing Zone 40",
    ])
    XCTAssertEqual(
      lines(LaunchEntry(id: "b", title: "B", rocket: .starship), MissionDetails(
        vehicle: .init(version: "V3", booster: "23", ship: "43"), boosterFlight: 1
      )),
      ["Rocket: Starship V3, Booster 23 and Ship 43", "Booster: First flight"]
    )
  }
}
