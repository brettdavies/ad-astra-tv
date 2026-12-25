import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class PlayerModelSavesPlaceTests: XCTestCase {
  private func playing(savesPlace: Bool) async throws -> PlayerFixture {
    let fixture = try PlayerFixture.make(options: WatchOptions(savesPlace: savesPlace), test: self)
    fixture.places.save(90, for: "recorded")
    fixture.startAndAttach()
    fixture.player.duration = 600
    fixture.player.position = 300
    await fixture.tick(12)
    return fixture
  }

  func testAPlayerThatSavesNoPlaceKeepsTheOldOneThroughTimeBackgroundingAndClosing() async throws {
    let fixture = try await playing(savesPlace: false)
    XCTAssertEqual(fixture.places.place(for: "recorded"), 90)
    fixture.model.scenePhaseChanged(.background)
    XCTAssertEqual(fixture.places.place(for: "recorded"), 90)
    fixture.model.close()
    XCTAssertEqual(fixture.places.place(for: "recorded"), 90)
  }

  func testAFeatureCannotTurnSavingBackOnForAPlayerThatSavesNoPlace() async throws {
    let fixture = try await playing(savesPlace: false)
    fixture.feature.context.setPlacePolicy(.save)
    fixture.player.position = 400
    await fixture.tick(12)
    fixture.model.close()
    XCTAssertEqual(fixture.places.place(for: "recorded"), 90)
  }

  func testAPlayerThatSavesAPlaceStillDoes() async throws {
    let fixture = try await playing(savesPlace: true)
    XCTAssertEqual(fixture.places.place(for: "recorded"), 300)
  }
}
