import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class PlayerModelHoldTests: XCTestCase {
  private func playingAt100() async throws -> PlayerFixture {
    let fixture = try PlayerFixture.make(test: self)
    fixture.startAndAttach()
    fixture.player.duration = 7200
    fixture.player.position = 100
    await fixture.tick(10)
    XCTAssertEqual(fixture.places.place(for: "recorded"), 100)
    return fixture
  }

  func testAHeldPlaceIsNotSavedWhenASaveFallsDue() async throws {
    let fixture = try await playingAt100()
    fixture.feature.context.holdPlaceSaves(true)
    fixture.player.position = 2806
    await fixture.tick(12)
    XCTAssertEqual(fixture.places.place(for: "recorded"), 100)
  }

  func testClosingWhileHeldKeepsTheOldPlace() async throws {
    let fixture = try await playingAt100()
    fixture.feature.context.holdPlaceSaves(true)
    fixture.player.position = 2806
    fixture.model.close()
    XCTAssertEqual(fixture.places.place(for: "recorded"), 100)
  }

  func testTheBackgroundWhileHeldKeepsTheOldPlace() async throws {
    let fixture = try await playingAt100()
    fixture.feature.context.holdPlaceSaves(true)
    fixture.player.position = 2806
    fixture.model.scenePhaseChanged(.background)
    XCTAssertEqual(fixture.places.place(for: "recorded"), 100)
  }

  func testReleasingLetsTheNextSaveThrough() async throws {
    let fixture = try await playingAt100()
    fixture.feature.context.holdPlaceSaves(true)
    fixture.player.position = 2806
    await fixture.tick(12)
    fixture.feature.context.holdPlaceSaves(false)
    fixture.player.position = 2900
    fixture.model.close()
    XCTAssertEqual(fixture.places.place(for: "recorded"), 2900)
  }

  func testAViewerMovingThePositionIsNotAJump() async throws {
    let fixture = try await playingAt100()
    fixture.model.userMoved(to: 300)
    fixture.player.position = 300
    await fixture.tick(10)
    XCTAssertEqual(fixture.places.place(for: "recorded"), 300)
  }
}
