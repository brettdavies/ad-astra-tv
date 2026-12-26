import Foundation

public extension Moment {
  var clockText: String {
    switch (kind, launchSeconds, place) {
    case (.start, _, _), (.liftoff, _, _): ""
    case let (_, seconds?, _) where usesTerms: LaunchClock.text(Double(seconds))
    case let (_, seconds?, _): LaunchClock.sinceLiftoff(seconds)
    case let (_, _, .position(seconds)): LaunchClock.remaining(seconds)
    default: ""
    }
  }

  var plannedName: String { plannedTitle ?? title }

  func spokenLabel(isWatching: Bool) -> String {
    var words = LaunchWords.spoken(title)
    if let launchSeconds, kind != .liftoff {
      words += ", \(usesTerms ? "T plus \(LaunchClock.units(launchSeconds))" : LaunchClock.spoken(Double(launchSeconds)))"
    }
    return isWatching ? "\(words), watching" : words
  }
}
