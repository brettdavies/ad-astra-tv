import Foundation

public enum TitleHold {
  public static let dueSeconds: Double = 60

  public static func holds(file: LaunchFile?, pictureDate: Date, now: Date) -> Bool {
    guard let file, HeadsUp.label(file: file, pictureDate: pictureDate, now: now) != nil else { return false }
    let remaining: Double? =
      switch file.status {
      case .scheduled:
        file.plannedLiftoffAt.map { $0.timeIntervalSince(pictureDate) }
      case .liftedOff:
        file.events.compactMap { file.date(of: $0)?.timeIntervalSince(pictureDate) }.filter { $0 > 0 }.min()
      case .holding, .scrubbed:
        nil
      }
    return remaining.map { $0 <= dueSeconds } ?? false
  }
}
