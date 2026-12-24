import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LaunchTogetherStartTests: XCTestCase {
  private func started(_ shown: [Flight] = [Flights.a, Flights.b], also: [Flight] = []) async throws -> TogetherRig {
    try await TogetherRig.make(showing: shown, also: also, test: self)
  }

  func testEveryPictureStartsThirtySecondsBeforeItsOwnLiftoffAtOneHostTimeReadFromThePictureWithTheSound() async throws {
    let rig = try await started()
    rig.setHost("a", 500)
    rig.setHost("b", 777)
    await rig.turnOn()
    XCTAssertTrue(rig.together.isOn)
    XCTAssertEqual(rig.fake("a").starts, [FakePlayer.Start(seconds: 2786, hostTime: 501, waited: false)])
    XCTAssertEqual(rig.fake("b").starts, [FakePlayer.Start(seconds: 2942, hostTime: 501, waited: false)])
  }

  func testTheSoundPictureSetsTheHostTimeEvenWhenItIsNotTheFirstPicture() async throws {
    let rig = try await started()
    rig.model.moved(to: "b")
    rig.setHost("a", 500)
    rig.setHost("b", 777)
    await rig.turnOn()
    XCTAssertEqual(rig.lastStart("a")?.hostTime, 778)
    XCTAssertEqual(rig.lastStart("b")?.hostTime, 778)
  }

  func testTheClockShowsMinusThirtyAfterTheStart() async throws {
    let rig = try await started()
    await rig.turnOn()
    XCTAssertEqual(rig.clock("a"), -30, accuracy: 0.001)
    XCTAssertEqual(rig.clock("b"), -30, accuracy: 0.001)
    XCTAssertTrue(rig.together.readout.isVisible)
    XCTAssertEqual(rig.together.readout.text, "T-0:30")
  }

  func testLiftoffStartsEveryPictureAgainThirtySecondsBeforeLiftoff() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(100)
    await rig.perform(.liftoff)
    XCTAssertEqual(rig.fake("a").starts.count, 2)
    XCTAssertEqual(rig.lastStart("a"), FakePlayer.Start(seconds: 2786, hostTime: 1101, waited: false))
    XCTAssertEqual(rig.lastStart("b"), FakePlayer.Start(seconds: 2942, hostTime: 1101, waited: false))
  }

  func testTheStartNeverGoesBeforeTheShortestLeadIn() async throws {
    let short = Flight(id: "s", leadIn: 12, hoursAgo: 4)
    let rig = try await started([Flights.a, short])
    await rig.turnOn()
    XCTAssertEqual(rig.lastStart("a")?.seconds, 2816 - 12)
    XCTAssertEqual(rig.lastStart("s")?.seconds, 0)
  }

  func testNextMomentGoesToTenSecondsBeforeTheEarliestMomentAcrossThePictures() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(130)
    XCTAssertEqual(rig.clock("a"), 100, accuracy: 0.001)
    await rig.perform(.nextMoment)
    XCTAssertEqual(rig.lastStart("a")?.seconds, rig.place("a", atClock: 240))
    XCTAssertEqual(rig.lastStart("b")?.seconds, rig.place("b", atClock: 240))
    XCTAssertEqual(rig.fake("a").starts.count, 2)
  }

  func testNextMomentIsNotOfferedOnceNoMomentIsMoreThanTenSecondsAhead() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(30 + 389 - 10)
    rig.model.openControls(.first)
    XCTAssertFalse(rig.model.controls.buttons.contains(.nextMoment))
    let before = rig.fake("a").starts.count
    await rig.perform(.nextMoment)
    XCTAssertEqual(rig.fake("a").starts.count, before)
  }

  func testAPictureStartingPastItsEndEndsInsteadOfJumping() async throws {
    let short = Flight(id: "s", leadIn: 2000, hoursAgo: 4, duration: 2200)
    let rig = try await started([Flights.a, short])
    await rig.turnOn()
    await rig.play(130)
    await rig.perform(.nextMoment)
    XCTAssertEqual(rig.tile("s").phase, .ended)
    XCTAssertEqual(rig.fake("s").starts.count, 1)
    XCTAssertEqual(rig.fake("a").starts.count, 2)
  }

  func testTurningItOffLeavesEveryPicturePlayingWhereItIsAndWaitingBackOn() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(50)
    let place = rig.fake("a").position
    await rig.perform(.launchTogether)
    XCTAssertFalse(rig.together.isOn)
    XCTAssertEqual(rig.fake("a").position, place)
    XCTAssertTrue(rig.fake("a").wantsToPlay)
    XCTAssertTrue(rig.fake("b").wantsToPlay)
    XCTAssertTrue(rig.fake("a").waitsToMinimizeStalling)
    XCTAssertTrue(rig.fake("b").waitsToMinimizeStalling)
    XCTAssertFalse(rig.together.readout.isVisible)
    XCTAssertEqual(rig.fake("a").starts.count, 1)
  }

  func testWhileItIsOnNoPlaceIsSavedAndFiveMinutesAfterTurningItOffTheyAre() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(600)
    XCTAssertNil(rig.rig.places.place(for: "a"))
    XCTAssertNil(rig.rig.places.place(for: "b"))
    await rig.perform(.launchTogether)
    await rig.play(250)
    XCTAssertNil(rig.rig.places.place(for: "a"))
    await rig.play(60)
    XCTAssertEqual(try XCTUnwrap(rig.rig.places.place(for: "a")), rig.fake("a").position, accuracy: 60)
    XCTAssertNotNil(rig.rig.places.place(for: "b"))
  }

  func testLeavingMultiviewWhileItIsOnSavesNothingForThePictures() async throws {
    let rig = try await started()
    await rig.turnOn()
    await rig.play(40)
    rig.model.close()
    XCTAssertNil(rig.rig.places.place(for: "a"))
    XCTAssertNil(rig.rig.places.place(for: "b"))
  }
}

extension TogetherRig {
  func tile(_ id: String) -> TileModel { rig.tile(id) }
}
