import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LaunchTogetherCoverTests: XCTestCase {
  private func started(_ shown: [Flight] = [Flights.a, Flights.b]) async throws -> TogetherRig {
    try await TogetherRig.make(showing: shown, test: self)
  }

  func testACoveredPictureShowsOnlyOnceEveryCoverIsLifted() async throws {
    let rig = try await started()
    let tile = rig.tile("a")
    XCTAssertTrue(tile.showsPicture)
    tile.cover(true)
    tile.cover(true)
    XCTAssertFalse(tile.showsPicture)
    tile.pictureChanged(true)
    XCTAssertFalse(tile.showsPicture)
    tile.cover(false)
    XCTAssertFalse(tile.showsPicture)
    tile.cover(false)
    XCTAssertTrue(tile.showsPicture)
    tile.cover(false)
    tile.cover(true)
    XCTAssertTrue(tile.isCovered, "a lift with no cover left a debt")
    tile.cover(false)
    XCTAssertTrue(tile.showsPicture)
  }

  func testLiftingACoverNeverShowsAPictureThatIsNotReadyOrNotAttached() async throws {
    let rig = try await started()
    let tile = rig.tile("a")
    tile.pictureChanged(false)
    tile.cover(true)
    tile.cover(false)
    XCTAssertFalse(tile.showsPicture)
    tile.pictureChanged(true)
    XCTAssertTrue(tile.showsPicture)
    tile.setAttached(false)
    tile.cover(true)
    tile.cover(false)
    XCTAssertFalse(tile.showsPicture)
  }

  func testTurningItOffWhileAVideoLoadsUncoversEveryPicture() async throws {
    let rig = try await started()
    rig.fake("b").loadHangs = true
    await rig.turnOn()
    XCTAssertTrue(rig.tile("b").isCovered)
    rig.together.turnOff()
    XCTAssertTrue(rig.model.tiles.allSatisfy { !$0.isCovered && $0.showsPicture })
  }
}
