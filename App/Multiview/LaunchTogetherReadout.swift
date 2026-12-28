import AdAstraCore
import Foundation

extension LaunchTogether {
  func refreshReadout() {
    let lead = leader(among: members)
    let seconds = sharedClock
    var names: [String: String] = [:]
    var clocks: [String: Double] = [:]
    for tile in active {
      if let coming = comingName(of: tile) {
        names[tile.id] = TogetherWords.next(coming)
      } else if let seconds, let zero = zero(of: tile) {
        names[tile.id] = TogetherRules.name(at: seconds, in: moments(of: tile), zero: zero, mode: mode)
      }
      if let own = clock(of: tile) { clocks[tile.id] = own }
    }
    if let seconds, let lead, !lead.isHeldByTogether { knownClock = seconds }
    readout.update(seconds: seconds, names: names, clocks: clocks, mode: mode, usesTerms: usesTerms)
  }

  /// What VoiceOver hears after a press on Next Moment: each event that is coming, once.
  var comingWords: String? {
    var events: [String] = []
    for name in active.compactMap(comingName(of:)) where !events.contains(name) { events.append(name) }
    return events.isEmpty ? nil : LaunchWords.spoken(TogetherWords.next(events.joined(separator: ", ")))
  }

  private func comingName(of tile: TileModel) -> String? {
    guard let seconds = sharedClock, let zero = zero(of: tile) else { return nil }
    return TogetherRules.comingName(at: seconds, jumpedTo: jumpedTo, in: moments(of: tile), zero: zero, mode: mode)
  }
}
