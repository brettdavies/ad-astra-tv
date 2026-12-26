import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

enum LandFlights {
  private static let quiet = [("Max Q", 58)]
  static let a = Flight(
    id: "a", leadIn: 2816, hoursAgo: 24, events: quiet, landings: [("Booster Catch", 400), ("Ship Catch", 3300)]
  )
  static let b = Flight(
    id: "b", leadIn: 2972, hoursAgo: 3, events: quiet, landings: [("Booster Splashdown", 380), ("Ship Splashdown", 3000)]
  )
  static let c = Flight(id: "c", leadIn: 1200, hoursAgo: 2, events: quiet, landings: [("Booster Landing", 503)])
  static let d = Flight(id: "d", leadIn: 600, hoursAgo: 1, events: quiet, landings: [("Ship Catch", 3200)])
  static let e = Flight(id: "e", leadIn: 900, hoursAgo: 5, events: quiet, landings: [("Booster Landing", 478)])
}

extension Flight {
  func landingAt(_ kind: LandingKind) -> Double { Double(landings.first { kind.owns($0.title) }?.at ?? 0) }
}

extension TogetherRig {
  func land() async {
    model.performLater(.landTogether)
    await settle()
  }

  /// A picture's clock from its own landing.
  func landingClock(_ id: String, _ kind: LandingKind = .booster) -> Double {
    clock(id) - (flights[id]?.landingAt(kind) ?? 0)
  }

  /// The place of picture `id` at `clock` seconds from its own landing.
  func placeAtLanding(_ id: String, _ clock: Double, _ kind: LandingKind = .booster) -> Double {
    place(id, atClock: (flights[id]?.landingAt(kind) ?? 0) + clock)
  }
}
