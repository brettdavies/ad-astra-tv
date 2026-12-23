import AdAstraCore
import Foundation

extension LaunchTogether {
  func refreshReadout() {
    let lead = leader(among: members)
    let seconds = lead.flatMap(clock(of:))
    var names: [String: String] = [:]
    var clocks: [String: Double] = [:]
    for tile in active {
      if let seconds, let name = TogetherRules.name(at: seconds, in: moments(of: tile)) { names[tile.id] = name }
      if let own = clock(of: tile) { clocks[tile.id] = own }
    }
    if let seconds, let lead, !lead.isHeldByTogether { lastRead = (seconds, services.time.now) }
    readout.update(seconds: seconds, names: names, clocks: clocks)
  }

  /// Where the clock has got to when no picture can be read, for a picture that has to start with nobody to follow.
  func lastKnownClock() -> Double? {
    guard let read = lastRead else { return nil }
    return viewerWantsPlay ? read.clock + services.time.now.timeIntervalSince(read.at) : read.clock
  }
}
