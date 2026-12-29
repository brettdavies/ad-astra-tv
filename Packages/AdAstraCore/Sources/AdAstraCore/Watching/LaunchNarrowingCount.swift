import Foundation

enum VideoCountLine {
  /// Plain words for the page at rest.
  static func make(count: Int, isRecent: Bool) -> String {
    "\(count) \(isRecent ? "recent " : "")livestream\(count == 1 ? "" : "s")"
  }
}
