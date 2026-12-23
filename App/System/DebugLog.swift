import Foundation

@MainActor
enum DebugLog {
  #if DEBUG
  private static let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("app.log")
  private static let start = ContinuousClock.now
  private static var hasStarted = false

  static func write(_ message: @autoclosure () -> String) {
    let elapsed = (ContinuousClock.now - start).components
    let seconds = Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18
    let line = String(format: "%8.2f ", seconds) + message() + "\n"
    if !hasStarted {
      hasStarted = true
      try? Data().write(to: fileURL)
    }
    guard let handle = try? FileHandle(forWritingTo: fileURL) else { return }
    defer { try? handle.close() }
    _ = try? handle.seekToEnd()
    try? handle.write(contentsOf: Data(line.utf8))
  }
  #else
  static func write(_ message: @autoclosure () -> String) {}
  #endif
}
