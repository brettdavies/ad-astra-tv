import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LaunchTogetherCorrectTests: XCTestCase {
  private func started(_ shown: [Flight] = [Flights.a, Flights.b], also: [Flight] = []) async throws -> TogetherRig {
    let rig = try await TogetherRig.make(showing: shown, also: also, test: self)
    await rig.turnOn()
    return rig
  }

  /// A correction takes effect one head start later; the pictures that were not moved play that second meanwhile.
  private func land(_ rig: TogetherRig, moved: String) {
    for tile in rig.model.tiles where tile.id != moved { rig.fake(tile.id).position += StepKeeper.headStart }
  }

  func testAMissOfFifteenThousandthsIsLeftAlone() async throws {
    let rig = try await started()
    rig.fake("b").position += 0.015
    await rig.play(2)
    XCTAssertEqual(rig.startsCount("a"), 1)
    XCTAssertEqual(rig.startsCount("b"), 1)
    XCTAssertFalse(rig.together.pendingCheck)
  }

  func testAMissOfThreeHundredthsStartsOnlyThatPictureAndNeverTheOneWithTheSound() async throws {
    let rig = try await started()
    rig.fake("b").position += 0.03
    let place = rig.fake("b").position + 2
    await rig.play(2)
    XCTAssertEqual(rig.startsCount("a"), 1)
    XCTAssertEqual(rig.startsCount("b"), 2)
    XCTAssertEqual(try XCTUnwrap(rig.lastStart("b")).seconds, place - 0.03 + 1, accuracy: 1e-6)
    XCTAssertEqual(rig.lastStart("b")?.hostTime, rig.fake("a").hostTime + 1)
  }

  func testOnlyThePicturesThatAreOffAreStartedWithThreePictures() async throws {
    let rig = try await started([Flights.a, Flights.b, Flights.c])
    rig.fake("b").position += 0.1
    await rig.play(2)
    XCTAssertEqual(rig.startsCount("a"), 1)
    XCTAssertEqual(rig.startsCount("b"), 2)
    XCTAssertEqual(rig.startsCount("c"), 1)
  }

  func testTheCheckGoesOnAfterACorrectionAndGivesUpAfterTwo() async throws {
    let rig = try await started()
    rig.fake("b").position += 0.05
    await rig.play(2)
    XCTAssertEqual(rig.startsCount("b"), 2)
    XCTAssertTrue(rig.together.pendingCheck)
    land(rig, moved: "b")
    rig.fake("b").position += 0.05
    await rig.play(2)
    XCTAssertEqual(rig.startsCount("b"), 3)
    land(rig, moved: "b")
    rig.fake("b").position += 0.05
    await rig.play(2)
    XCTAssertEqual(rig.startsCount("b"), 3)
    XCTAssertFalse(rig.together.pendingCheck)
    await rig.play(10)
    XCTAssertEqual(rig.startsCount("b"), 3)
    XCTAssertEqual(rig.startsCount("a"), 1)
  }

  func testACorrectionThatWorkedEndsTheCheck() async throws {
    let rig = try await started()
    rig.fake("b").position += 0.05
    await rig.play(2)
    land(rig, moved: "b")
    await rig.play(2)
    XCTAssertEqual(rig.startsCount("b"), 2)
    XCTAssertFalse(rig.together.pendingCheck)
  }

  func testANewStallAllowsTwoMoreCorrections() async throws {
    let rig = try await started()
    for _ in 0 ..< 2 {
      rig.fake("b").position += 0.05
      await rig.play(2)
      land(rig, moved: "b")
    }
    rig.fake("b").position += 0.05
    await rig.play(2)
    XCTAssertEqual(rig.startsCount("b"), 3)
    await rig.stall("b")
    XCTAssertEqual(rig.startsCount("a"), 2)
    XCTAssertEqual(rig.startsCount("b"), 4)
    rig.fake("b").position += 0.05
    await rig.play(2)
    XCTAssertEqual(rig.startsCount("b"), 5)
    XCTAssertEqual(rig.startsCount("a"), 2)
  }

  func testAWobbleOfFiftyThousandthsInTheStampsAloneCausesNoCorrection() async throws {
    let rig = try await started()
    rig.fake("b").dateShift = { _ in 0.05 }
    await rig.play(2)
    XCTAssertEqual(rig.startsCount("b"), 1)
    XCTAssertEqual(try XCTUnwrap(rig.together.clock(of: rig.tile("b"))), rig.clock("b"), accuracy: 1e-6)
    XCTAssertEqual(try XCTUnwrap(rig.together.dateClock(of: rig.tile("b"))), rig.clock("b") + 0.05, accuracy: 1e-6)
    await rig.play(300)
    XCTAssertEqual(rig.startsCount("a"), 1)
    XCTAssertEqual(rig.startsCount("b"), 1)
  }

  func testAPictureWhoseStampsJumpMoreThanAQuarterSecondIsReadByItsStamps() async throws {
    let rig = try await started()
    rig.fake("b").dateShift = { _ in 3 }
    XCTAssertEqual(try XCTUnwrap(rig.together.clock(of: rig.tile("b"))), rig.clock("b") + 3, accuracy: 1e-6)
  }

  func testAPictureWithNoMappedZeroIsReadByItsStamps() async throws {
    let rig = try await started()
    rig.together.zeros = [:]
    XCTAssertEqual(try XCTUnwrap(rig.together.clock(of: rig.tile("b"))), rig.clock("b"), accuracy: 1e-6)
    XCTAssertNil(rig.together.positionClock(of: rig.tile("b"), at: 1))
  }

  func testAJoiningPictureMapsItsZeroAndIsPlacedByIt() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], also: [Flights.e], test: self)
    await rig.turnOn()
    await rig.play(30 + 392)
    try await rig.add(Flights.e)
    let zero = try XCTUnwrap(rig.together.zeros["e"])
    XCTAssertEqual(zero.position, Flights.e.leadIn, accuracy: 1e-6)
    XCTAssertEqual(try XCTUnwrap(rig.lastStart("e")).seconds, zero.position + 393, accuracy: 1e-6)
    XCTAssertEqual(rig.startsCount("a"), 1)
  }
}
