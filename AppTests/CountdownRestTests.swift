@testable import AdAstraTV
import XCTest

@MainActor
final class CountdownRestTests: CountdownTestCase {
  func testItRestsAfterTwentySecondsAndTheFirstPressOnlyWakesIt() async throws {
    let bed = try await open([("a", 3 * 86400)])
    await bed.fixture.pass(17)
    XCTAssertFalse(bed.countdown.isResting)
    await bed.fixture.pass(1)
    XCTAssertTrue(bed.countdown.isResting, "no rest after 20 seconds")

    bed.countdown.wakeFromRest()

    XCTAssertFalse(bed.countdown.isResting)
    XCTAssertEqual(bed.fixture.model.screen.name, "countdown", "the waking press did something else")
    await bed.fixture.pass(19)
    XCTAssertFalse(bed.countdown.isResting, "the timer was not started again")
    await bed.fixture.pass(1)
    XCTAssertTrue(bed.countdown.isResting)
  }

  func testACallOffWakesTheRestingScreenAndItStaysLitLonger() async throws {
    let bed = try await open([("a", 600)])
    await bed.fixture.pass(18)
    XCTAssertTrue(bed.countdown.isResting)

    var lit = 0.0
    while lit <= CountdownModel.endedSeconds {
      bed.fixture.serveFile("a", "scrubbed")
      await bed.fixture.pass(10)
      XCTAssertEqual(bed.countdown.state, .calledOff)
      if bed.countdown.isResting { break }
      lit += 10
    }
    XCTAssertGreaterThanOrEqual(lit, CountdownModel.endedSeconds - 10, "it did not wake, or rested as soon as a running clock does")
    XCTAssertTrue(bed.countdown.isResting, "it never rested again")
  }

  func testAPressWhileAwakeStartsTheTwentySecondsAgain() async throws {
    let bed = try await open([("a", 3 * 86400)])
    await bed.fixture.pass(15)
    bed.countdown.pressedWhileAwake()
    await bed.fixture.pass(10)
    XCTAssertFalse(bed.countdown.isResting)
    await bed.fixture.pass(10)
    XCTAssertTrue(bed.countdown.isResting)
  }

  func testAPressDuringRestDoesNotStartTheTimer() async throws {
    let bed = try await open([("a", 3 * 86400)])
    await bed.fixture.pass(18)
    XCTAssertTrue(bed.countdown.isResting)

    bed.countdown.pressedWhileAwake()

    XCTAssertTrue(bed.countdown.isResting, "an observed press woke it before the screen did")
  }

  func testTheRestingClockMovesEveryThirtySecondsAndComesRoundAfterFourSpots() async throws {
    let bed = try await open([("a", 3 * 86400)])
    await bed.fixture.pass(18)
    var spots = [bed.countdown.spot]

    for _ in 0 ..< 4 {
      await bed.fixture.pass(29)
      XCTAssertEqual(bed.countdown.spot, spots.last, "the clock moved early")
      await bed.fixture.pass(1)
      spots.append(bed.countdown.spot)
    }

    XCTAssertEqual(spots, [0, 1, 2, 3, 0])
  }

  func testItNeverRestsWhileAssistiveTimersAreHeld() async throws {
    let bed = try await open([("a", 3 * 86400)], holdsTimers: true)

    await bed.fixture.pass(120)

    XCTAssertFalse(bed.countdown.isResting)
  }
}
