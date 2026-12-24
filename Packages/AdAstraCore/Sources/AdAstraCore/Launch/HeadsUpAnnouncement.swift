import Foundation

public struct HeadsUpAnnouncer: Sendable {
  private var last: LaunchStatus?

  public init() {}

  public mutating func words(status: LaunchStatus?, title: String, words: LaunchWords = LaunchWords()) -> String? {
    guard let status else { return nil }
    defer { last = status }
    guard let previous = last, previous != status else { return nil }
    switch (previous, status) {
    case (_, .holding): return "\(title): countdown on hold."
    case (.holding, .scheduled): return "\(title): countdown running again."
    case (_, .scrubbed): return "\(title): \(words.scrubbed.lowercased())."
    default: return nil
    }
  }
}
