import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MomentsWordsTests: XCTestCase {
  private func open(landingSite: String?) async throws -> MomentsRig {
    let rig = try MomentsRig.make(features: [], test: self)
    rig.serveCatalog(landingSite: landingSite)
    await rig.startCatalog()
    return rig
  }

  func testWithTheSettingOffTheWordsAreThePlainOnesWhateverTheSite() async throws {
    let rig = try await open(landingSite: "drone-ship")
    XCTAssertEqual(rig.fixture.services.launchWords(for: MomentsData.launchID), LaunchWords())
    XCTAssertEqual(rig.fixture.services.launchWords(for: nil), LaunchWords())
  }

  func testWithTheSettingOnTheWordsCarryTheLaunchsLandingSite() async throws {
    let rig = try await open(landingSite: "drone-ship")
    rig.fixture.services.preferences.spaceflightTerms = true
    XCTAssertEqual(
      rig.fixture.services.launchWords(for: MomentsData.launchID),
      LaunchWords(usesTerms: true, landingSite: .droneShip)
    )
  }

  func testAnUnknownLaunchAnAbsentSiteOrNoIDHasNoSite() async throws {
    let rig = try await open(landingSite: nil)
    rig.fixture.services.preferences.spaceflightTerms = true
    let terms = LaunchWords(usesTerms: true)
    XCTAssertEqual(rig.fixture.services.launchWords(for: MomentsData.launchID), terms)
    XCTAssertEqual(rig.fixture.services.launchWords(for: "launch-z"), terms)
    XCTAssertEqual(rig.fixture.services.launchWords(for: nil), terms)
  }
}
