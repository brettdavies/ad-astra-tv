import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LaunchTogetherExactTests: XCTestCase {
  private func flight(_ base: Flight, exactBy offset: Double?) -> Flight {
    var flight = base
    flight.exactOffset = offset
    return flight
  }

  private func started(_ shown: [Flight]) async throws -> TogetherRig {
    let rig = try await TogetherRig.make(showing: shown, test: self)
    await rig.turnOn()
    return rig
  }

  /// The launch clock a picture reads, worked out from its own flight rather than from the model.
  private func exactClock(_ rig: TogetherRig, _ id: String) throws -> Double {
    let flight = try XCTUnwrap(rig.flights[id])
    return rig.fake(id).position - (flight.leadIn + (flight.exactOffset ?? 0))
  }

  func testAfterTheStartBothPicturesReadTheSameLaunchClock() async throws {
    let rig = try await started([flight(Flights.a, exactBy: 0.4), flight(Flights.b, exactBy: -0.3)])
    let a = try exactClock(rig, "a")
    let b = try exactClock(rig, "b")
    XCTAssertEqual(a, -30, accuracy: 0.01)
    XCTAssertEqual(b, -30, accuracy: 0.01)
    XCTAssertEqual(a, b, accuracy: 0.01)
    XCTAssertEqual(try XCTUnwrap(rig.together.clock(of: rig.tile("a"))), a, accuracy: 0.01)
    XCTAssertEqual(try XCTUnwrap(rig.together.clock(of: rig.tile("b"))), b, accuracy: 0.01)
  }
}
