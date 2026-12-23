import Foundation

public extension Moment {
  var clockText: String {
    switch (kind, launchSeconds, place) {
    case (.start, _, _): "0:00"
    case let (_, seconds?, _): LaunchClock.text(Double(seconds))
    case let (_, _, .position(seconds)): LaunchClock.remaining(seconds)
    default: ""
    }
  }

  func spokenLabel(isWatching: Bool) -> String {
    var words = title
    if kind != .liftoff, let launchSeconds { words += ", \(LaunchClock.spoken(Double(launchSeconds)))" }
    return isWatching ? "\(words), watching" : words
  }
}
