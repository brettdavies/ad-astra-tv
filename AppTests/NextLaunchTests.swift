import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import Observation
import XCTest

@MainActor
final class NextLaunchTests: XCTestCase {
  private typealias Feed = ManifestFeed

  private final class Flag: @unchecked Sendable {
    var isSet = false
  }

  private func planned(_ seconds: Double, _ fixture: AppFixture) -> Date {
    fixture.clock.addingTimeInterval(seconds)
  }

  private func opened(
    _ seconds: [(String, Double)], precision: String = "minute", videos: [[String: Any]] = []
  ) async throws -> AppFixture {
    let fixture = try AppFixture(test: self)
    let launches = seconds.map { Feed.plannedLaunch($0.0, at: fixture.clock.addingTimeInterval($0.1), precision: precision) }
    for (id, ahead) in seconds { fixture.serveFile(id, "scheduled", planned: planned(ahead, fixture)) }
    let ok = await fixture.openWith(videos, launches: launches)
    XCTAssertTrue(ok)
    await settle()
    return fixture
  }

  func testTheModelChoosesTheSoonestLaunchAndWritesTheButtonText() async throws {
    let fixture = try await opened([("later", 7200), ("sooner", 3600)])

    XCTAssertEqual(fixture.model.nextLaunch.launchID, "sooner")
    let when = LaunchDateText.button(planned(3600, fixture), now: fixture.clock, calendar: .autoupdatingCurrent)
    XCTAssertEqual(fixture.model.nextLaunchText, "Next Launch, \(when)")
  }

  func testWithNoLaunchThereIsNoTextAndNoTimerIsStarted() async throws {
    let fixture = try AppFixture(test: self)
    let isOpen = await fixture.openWith(launches: [])
    XCTAssertTrue(isOpen)
    await settle()
    XCTAssertFalse(fixture.model.isTickingNextLaunch, "a timer started with no launch known")

    XCTAssertNil(fixture.model.nextLaunch.launchID)
    XCTAssertNil(fixture.model.nextLaunchText)
    let withoutLaunch = fixture.time.pendingSleepers
    await fixture.pass(5)
    XCTAssertEqual(fixture.time.pendingSleepers, withoutLaunch, "a timer runs with no launch known")
    XCTAssertFalse(fixture.model.isTickingNextLaunch)
  }

  func testTheTextChangesWithTheClockAndTheLaunchIsLeftWhenItsTimePasses() async throws {
    let fixture = try await opened([("a", 120)])
    XCTAssertNotNil(fixture.model.nextLaunchText)

    await fixture.pass(130)

    XCTAssertNil(fixture.model.nextLaunchText, "the button stays after the planned time")
  }

  func testTheModelIsAssignedOnlyWhenTheChoiceChanges() async throws {
    let fixture = try await opened([("a", 7200)])
    let changed = Flag()
    withObservationTracking {
      _ = fixture.model.nextLaunch
      _ = fixture.model.nextLaunchText
    } onChange: {
      changed.isSet = true
    }

    await fixture.pass(30)

    XCTAssertFalse(changed.isSet, "the model was assigned while nothing changed")
  }

  func testAFarLaunchHasNoFileUntilItsCountdownIsOpenOrItIsNear() async throws {
    let fixture = try await opened([("a", 7200)])
    await fixture.pass(2)
    XCTAssertFalse(fixture.hasRequested("a"), "a file was asked for two hours ahead")

    fixture.model.show(.countdown(launchID: "a"))
    await fixture.pass(2)
    XCTAssertTrue(fixture.hasRequested("a"), "an open countdown has no file")
    XCTAssertTrue(fixture.hasFile("a"))

    fixture.model.show(.gallery(focus: nil))
    await fixture.pass(2)
    XCTAssertFalse(fixture.hasFile("a"), "the file was kept after the countdown closed")
  }

  func testTheFileIsAskedForAMinuteBeforeTheLastFifteenMinutes() async throws {
    let fixture = try await opened([("a", 1080)])
    await fixture.pass(1)
    XCTAssertFalse(fixture.hasRequested("a"), "a file was asked for 18 minutes ahead")

    await fixture.pass(122)

    XCTAssertTrue(fixture.hasRequested("a"), "no file 16 minutes ahead")
  }

  func testAChosenLaunchWhoseListEntryLosesItsTimeAsksForTheFile() async throws {
    let fixture = try await opened([("a", 7200)])
    XCTAssertEqual(fixture.model.nextLaunch.launchID, "a")
    XCTAssertFalse(fixture.hasRequested("a"))

    fixture.publish(launches: [Feed.plannedLaunch("a", at: nil)])
    await fixture.refreshCatalog()
    await fixture.pass(2)

    XCTAssertEqual(fixture.model.nextLaunch.launchID, "a", "the launch was dropped with its time")
    XCTAssertTrue(fixture.hasRequested("a"), "no file was asked for without a time in the list")
  }

  func testStoppingReleasesEveryFile() async throws {
    let fixture = try await opened([("a", 600)])
    await fixture.pass(2)
    XCTAssertTrue(fixture.hasFile("a"))

    fixture.model.stop()

    XCTAssertFalse(fixture.hasFile("a"))
  }

  func testALaunchThatLiftedOffKeepsItsFileForThirtyMinutesThenReleasesIt() async throws {
    let fixture = try await opened([("a", 600)])
    await fixture.pass(2)
    XCTAssertEqual(fixture.model.nextLaunch.launchID, "a")

    fixture.serveFile("a", "lifted-off")
    await fixture.pass(8)
    XCTAssertNil(fixture.model.nextLaunch.launchID, "a lifted-off launch is still chosen")
    XCTAssertNil(fixture.model.nextLaunchText)
    XCTAssertTrue(fixture.hasFile("a"))

    await fixture.pass(1700)
    XCTAssertTrue(fixture.hasFile("a"), "the file was released before 30 minutes")
    await fixture.pass(150)
    XCTAssertFalse(fixture.hasFile("a"), "the file was kept for more than 30 minutes")
  }

  func testALiftoffThatIsCorrectedToAHoldBringsTheLaunchBackWithANewTime() async throws {
    let fixture = try await opened([("a", 600)])
    await fixture.pass(2)
    fixture.serveFile("a", "lifted-off")
    await fixture.pass(8)
    XCTAssertNil(fixture.model.nextLaunch.launchID)

    await fixture.pass(60)
    let later = planned(7200, fixture)
    fixture.publish(launches: [Feed.plannedLaunch("a", at: later)])
    fixture.serveFile("a", "holding", planned: later)
    await fixture.refreshCatalog()
    await fixture.pass(8)

    XCTAssertEqual(fixture.model.nextLaunch.launchID, "a", "the launch did not return")
    XCTAssertEqual(fixture.model.nextLaunch.state(now: fixture.clock, calendar: .autoupdatingCurrent), .hold)
    XCTAssertNotNil(fixture.model.nextLaunchText)
  }
}
