import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LaunchTogetherWordsTests: XCTestCase {
  private let cutoff = Flight(id: "a", leadIn: 2816, hoursAgo: 24, events: [("Ship Engine Cutoff", 100)])

  private func name(terms: Bool) async throws -> String? {
    let rig = try await TogetherRig.make(showing: [cutoff, Flights.c], test: self)
    rig.model.services.preferences.spaceflightTerms = terms
    await rig.turnOn()
    await rig.play(30 + 100)
    return rig.together.readout.names["a"]
  }

  func testAMomentNameUnderAPictureFollowsTheSetting() async throws {
    let plain = try await name(terms: false)
    XCTAssertEqual(plain, "Ship Engine Cutoff")
    let terms = try await name(terms: true)
    XCTAssertEqual(terms, "SECO")
  }
}
