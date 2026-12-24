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

  func testThePictureIsCoveredAndPausedWhenItsZeroIsJumpedToAndShownOnceItStandsAtTheStart() async throws {
    let rig = try await started()
    XCTAssertTrue(rig.tile("b").showsPicture)
    let once = rig.onDateJump(of: "b") { [tile = rig.tile("b"), fake = rig.fake("b")] once in
      once.seen = "\(tile.isCovered) \(tile.showsPicture) \(fake.wantsToPlay)"
    }
    await rig.turnOn()
    XCTAssertEqual(once.seen, "true false false")
    XCTAssertEqual(rig.startsCount("b"), 1)
    XCTAssertFalse(rig.tile("b").isCovered)
    XCTAssertTrue(rig.tile("b").showsPicture)
  }

  func testAKeptZeroNeedsNoCover() async throws {
    let rig = try await started()
    await rig.turnOn()
    let once = Once()
    rig.fake("a").dateShift = { [tile = rig.tile("a")] _ in
      once.seen = (once.seen ?? "") + (tile.isCovered ? "covered " : "shown ")
      return 0
    }
    rig.together.startAgain()
    await settle()
    XCTAssertEqual(rig.startsCount("a"), 2)
    XCTAssertTrue(try XCTUnwrap(once.seen).contains("shown"), "the picture was never read")
    XCTAssertFalse(try XCTUnwrap(once.seen).contains("covered"))
    XCTAssertTrue(rig.tile("a").showsPicture)
  }

  func testAPictureThatCannotBeMovedIsUncoveredAgain() async throws {
    let rig = try await started()
    rig.fake("b").seeksSucceed = false
    await rig.turnOn()
    XCTAssertEqual(rig.startsCount("b"), 0)
    XCTAssertFalse(rig.tile("b").isCovered)
    XCTAssertTrue(rig.tile("b").showsPicture)
    XCTAssertFalse(rig.tile("a").isCovered)
  }

  func testTurningItOffWhileAZeroIsBeingMappedUncoversEveryPicture() async throws {
    let rig = try await started()
    let once = rig.onDateJump(of: "b") { [together = rig.together, tile = rig.tile("b")] once in
      once.seen = "\(tile.isCovered)"
      together.turnOff()
    }
    await rig.turnOn()
    XCTAssertEqual(once.seen, "true")
    XCTAssertTrue(rig.model.tiles.allSatisfy { !$0.isCovered && $0.showsPicture })
  }

  func testAPictureThatGetsANewPlayerWhileItsZeroIsBeingMappedEndsUncovered() async throws {
    let rig = try await started()
    let replacement = FakePlayer()
    replacement.dateOrigin = Flights.b.origin
    replacement.duration = Double(Flights.b.duration)
    replacement.hostTime = 1000
    let once = rig.onDateJump(of: "b") { [together = rig.together, tile = rig.tile("b")] once in
      once.seen = "\(tile.isCovered)"
      tile.adopt(replacement)
      together.joined(tile)
    }
    await rig.turnOn()
    XCTAssertEqual(once.seen, "true")
    XCTAssertEqual(replacement.starts.count, 1)
    XCTAssertTrue(rig.model.tiles.allSatisfy { !$0.isCovered && $0.showsPicture })
  }

  func testAnEarlierAttemptThatEndsLateDoesNotUncoverTheOneThatIsStillMapping() async throws {
    let rig = try await started()
    let held = rig.fake("b")
    held.holdsSeeks = true
    await rig.turnOn()
    let first = await waitUntil { held.heldSeekCount == 1 }
    XCTAssertTrue(first, "the first attempt never reached its jump")
    rig.together.startAgain()
    let second = await waitUntil { held.heldSeekCount == 2 }
    XCTAssertTrue(second, "the second attempt never reached its jump")
    held.releaseHeldSeeks(1)
    await settle()
    XCTAssertEqual(held.heldSeekCount, 1)
    XCTAssertTrue(rig.tile("b").isCovered)
    XCTAssertFalse(rig.tile("b").showsPicture)
    held.holdsSeeks = false
    held.releaseHeldSeeks()
    await settle()
    XCTAssertEqual(rig.startsCount("b"), 1)
    XCTAssertFalse(rig.tile("b").isCovered)
    XCTAssertTrue(rig.tile("b").showsPicture)
  }

  func testOnlyTheJoiningPictureIsCoveredWhenItJoinsAGroupThatIsPlaying() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(60)
    rig.together.zeros["b"] = nil
    let once = rig.onDateJump(of: "b") { [a = rig.tile("a"), b = rig.tile("b")] once in
      once.seen = "\(a.isCovered) \(b.isCovered) \(a.player.wantsToPlay)"
    }
    rig.together.joined(rig.tile("b"))
    await settle()
    XCTAssertEqual(once.seen, "false true true")
    XCTAssertFalse(rig.tile("b").isCovered)
    XCTAssertTrue(rig.tile("b").showsPicture)
  }
}
