import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
class CountdownTestCase: XCTestCase {
  typealias Feed = ManifestFeed

  final class Spoken {
    var words: [String] = []
  }

  struct Bed {
    let fixture: AppFixture
    let countdown: CountdownModel
    let wake: WakeLock
    let spoken: Spoken
  }

  func open(
    _ launches: [(String, Double)], precision: String = "minute", videos: [[String: Any]] = [], on id: String = "a",
    holdsTimers: Bool = false
  ) async throws -> Bed {
    let fixture = try AppFixture(test: self)
    let entries = launches.map {
      Feed.plannedLaunch($0.0, at: fixture.clock.addingTimeInterval($0.1), precision: precision)
    }
    for (name, seconds) in launches {
      fixture.serveFile(
        name, "scheduled", planned: precision == "day" ? nil : fixture.clock.addingTimeInterval(seconds)
      )
    }
    let ok = await fixture.openWith(videos, launches: entries)
    XCTAssertTrue(ok)
    fixture.model.handle(.countdown(launchID: id))
    fixture.model.viewerActed = false
    let spoken = Spoken()
    let wake = WakeLock()
    let countdown = CountdownModel(
      launchID: id, model: fixture.model, holdsTimers: { holdsTimers }, announce: { spoken.words.append($0) },
      wakeLock: wake
    )
    countdown.start()
    addTeardownBlock { @MainActor in countdown.stop() }
    await fixture.pass(2)
    return Bed(fixture: fixture, countdown: countdown, wake: wake, spoken: spoken)
  }
}
