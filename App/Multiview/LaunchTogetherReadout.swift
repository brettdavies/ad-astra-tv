import AdAstraCore
import Foundation

extension LaunchTogether {
  func refreshReadout() {
    let lead = leader(among: members)
    let seconds = lead.flatMap(clock(of:))
    var names: [String: String] = [:]
    var clocks: [String: Double] = [:]
    for tile in active {
      if let seconds, let zero = liftoff(of: tile),
         let name = TogetherRules.name(at: seconds, in: moments(of: tile), zero: zero) { names[tile.id] = name }
      if let own = clock(of: tile) { clocks[tile.id] = own }
    }
    if let seconds, let lead, !lead.isHeldByTogether { knownClock = seconds }
    readout.update(seconds: seconds, names: names, clocks: clocks)
  }
}
