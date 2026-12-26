import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LaunchTogetherLiveLineTests: XCTestCase {
  private let live = MultiviewVideos.video("v9", minutesAgo: 0.5)

  func testABroadcastGoingLiveWhileItIsOnGetsALineThatOffersToWatchItAndTheCountLineIsGone() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b, Flights.c], test: self)
    await rig.turnOn()
    await rig.goLive(live)
    XCTAssertEqual(rig.model.liveWords, "Title v9 is live. Press Down to see it.")
    XCTAssertEqual(rig.rig.spoken.last, "Title v9 is live. Press Down to see it.")
    XCTAssertNil(rig.model.moreLine)
    XCTAssertEqual(Set(rig.model.tiles.map(\.id)), ["a", "b", "c"])
    XCTAssertEqual(rig.model.soundID, "a")
    XCTAssertTrue(rig.together.isOn)
  }

  func testWithItOffTheLineKeepsItsInstructionAndTheCountLineShows() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b, Flights.c], test: self)
    await rig.goLive(live)
    XCTAssertEqual(rig.model.liveWords, TileWords.liveLine("Title v9", canAdd: true))
    XCTAssertEqual(rig.model.moreLine, TileWords.moreLive(1))
  }
}
