import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LaunchTogetherSignedTests: XCTestCase {
  private func unsigned(_ flight: Flight) -> Flight {
    var changed = flight
    changed.isFileSigned = false
    return changed
  }

  func testAFileThatIsNotSignedOffGivesNoModeButtonAndTurnsNothingOn() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, unsigned(Flights.b)], test: self)
    XCTAssertEqual(rig.together.controls, .unavailable)
    rig.model.openControls(.first)
    XCTAssertFalse(rig.model.controls.buttons.contains(.launchTogether))
    await rig.perform(.launchTogether)
    XCTAssertFalse(rig.together.isOn)
    XCTAssertEqual(rig.startsCount("a"), 0)
  }

  func testAFileThatIsNotSignedOffIsNotInTheRowWhileAModeIsOn() async throws {
    let rig = try await TogetherRig.make(
      showing: [Flights.a, Flights.b], also: [unsigned(Flights.c), Flights.d], test: self
    )
    await rig.turnOn()
    rig.model.openControls(.first)
    await settle()
    await rig.rig.tick(1)
    XCTAssertEqual(rig.model.controls.row.map(\.id), ["d"])
  }

  func testLaunchTogetherStaysOnWithTheSameClockWhenANewFileLosesTheSignOff() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    await rig.turnOn()
    await rig.play(60)
    try await rig.republish(Flights.a)
    let starts = (a: rig.startsCount("a"), b: rig.startsCount("b"))
    let clock = try XCTUnwrap(rig.together.sharedClock)
    try await rig.republish(unsigned(Flights.a))
    let file = try XCTUnwrap(rig.model.services.launches.launchFile("launch-a"))
    XCTAssertFalse(file.isLiftoffSignedOff, "the newer file was not read")
    XCTAssertTrue(rig.together.isOn)
    XCTAssertEqual(rig.together.mode, .launch)
    XCTAssertEqual(try XCTUnwrap(rig.together.sharedClock), clock, accuracy: 1e-6)
    XCTAssertEqual(rig.startsCount("a"), starts.a)
    XCTAssertEqual(rig.startsCount("b"), starts.b)
    XCTAssertEqual(rig.together.members.map(\.id), ["a", "b"])
    await rig.perform(.liftoff)
    XCTAssertEqual(rig.startsCount("a"), starts.a + 1)
    XCTAssertEqual(rig.startsCount("b"), starts.b + 1)
  }

  func testLandTogetherStaysOnWithTheSameClockWhenANewFileLosesTheSignOff() async throws {
    let rig = try await TogetherRig.make(showing: [LandFlights.a, LandFlights.c], test: self)
    await rig.land()
    XCTAssertEqual(rig.together.mode, .land(.booster))
    await rig.play(30)
    try await rig.republish(LandFlights.a)
    let starts = (a: rig.startsCount("a"), c: rig.startsCount("c"))
    let clock = try XCTUnwrap(rig.together.sharedClock)
    try await rig.republish(unsigned(LandFlights.a))
    let file = try XCTUnwrap(rig.model.services.launches.launchFile("launch-a"))
    XCTAssertFalse(file.events.contains { $0.isSignedOff }, "the newer file was not read")
    XCTAssertTrue(rig.together.isOn)
    XCTAssertEqual(rig.together.mode, .land(.booster))
    XCTAssertEqual(try XCTUnwrap(rig.together.sharedClock), clock, accuracy: 1e-6)
    XCTAssertEqual(rig.startsCount("a"), starts.a)
    XCTAssertEqual(rig.startsCount("c"), starts.c)
    XCTAssertEqual(rig.together.members.map(\.id), ["a", "c"])
    await rig.perform(.landing)
    XCTAssertEqual(rig.startsCount("a"), starts.a + 1)
    XCTAssertEqual(rig.startsCount("c"), starts.c + 1)
  }
}
