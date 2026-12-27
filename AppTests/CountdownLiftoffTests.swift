import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class CountdownLiftoffTests: CountdownTestCase {
  private static let said = "Liftoff. No livestream has started."

  /// A page whose launch has just lifted off, with another launch next.
  private func openedThroughLiftoff(videos: [[String: Any]] = []) async throws -> Bed {
    let bed = try await open([("a", 600), ("b", 86400 * 3)], videos: videos)
    bed.fixture.serveFile("a", "lifted-off")
    await bed.fixture.pass(8)
    XCTAssertEqual(bed.fixture.model.nextLaunch.launchID, "b")
    return bed
  }

  private func shown(_ bed: Bed) -> String {
    [bed.countdown.words.main, bed.countdown.words.detail].compactMap(\.self).joined(separator: " ")
  }

  func testAfterALiftoffWithNoLivestreamThePageStaysOnItsLaunchAndSaysSoOnce() async throws {
    let bed = try await openedThroughLiftoff()

    XCTAssertEqual(bed.fixture.model.screen.name, "countdown", "the page closed with no word")
    XCTAssertEqual(shown(bed), Self.said)
    XCTAssertEqual(bed.countdown.promises, [])
    XCTAssertEqual(bed.countdown.title, "Launch a")
    await bed.fixture.pass(30)
    XCTAssertEqual(bed.spoken.words, [Self.said])
  }

  func testAfterALiftoffWhoseLivestreamHasEndedThePageGoesToTheGallery() async throws {
    let bed = try await openedThroughLiftoff(videos: [Feed.broadcast("show", of: "a", state: "ended")])

    XCTAssertEqual(bed.fixture.model.screen.name, "gallery")
    XCTAssertEqual(bed.spoken.words, [])
  }

  func testTheTVMaySleepFiveMinutesAfterTheLiftoffShows() async throws {
    let bed = try await openedThroughLiftoff()

    await bed.fixture.pass(280, every: 5)
    XCTAssertTrue(bed.wake.reasons.contains(CountdownModel.wakeReason), "the TV slept early")
    XCTAssertFalse(bed.countdown.isResting)
    await bed.fixture.pass(25, every: 5)
    XCTAssertTrue(bed.wake.reasons.isEmpty, "the TV is still kept awake")
    XCTAssertEqual(bed.fixture.model.screen.name, "countdown")
    await bed.fixture.pass(2400)
    XCTAssertEqual(shown(bed), Self.said, "the words left with the launch's file")
  }

  func testALivestreamThatStartsAfterTheLiftoffPlays() async throws {
    let bed = try await openedThroughLiftoff()

    bed.fixture.publish([Feed.broadcast("show", of: "a")], launches: [Feed.plannedLaunch("a", at: nil)])
    await bed.fixture.refreshCatalog()

    guard case let .player(player, _) = bed.fixture.model.screen else { return XCTFail(bed.fixture.model.screen.name) }
    XCTAssertEqual(player.video.id, "show")
  }

  func testALiftoffCorrectedToAHoldGoesBackToTheCountdown() async throws {
    let bed = try await openedThroughLiftoff()
    let planned = bed.fixture.clock.addingTimeInterval(1200)
    bed.fixture.publish(launches: [Feed.plannedLaunch("a", at: planned)])
    bed.fixture.serveFile("a", "holding", planned: planned)
    await bed.fixture.refreshCatalog()
    await bed.fixture.pass(8)

    XCTAssertEqual(bed.countdown.words.main, "Countdown on hold")
    XCTAssertEqual(bed.fixture.model.screen.name, "countdown")
  }
}
