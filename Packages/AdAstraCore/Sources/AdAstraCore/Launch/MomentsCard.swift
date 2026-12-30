import Foundation

public extension Moment {
  var clockText: String {
    guard kind != .liftoff, let launchSeconds else { return "" }
    return usesTerms ? LaunchClock.text(Double(launchSeconds)) : LaunchClock.sinceLiftoff(launchSeconds)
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
