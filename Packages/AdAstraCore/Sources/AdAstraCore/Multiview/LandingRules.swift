import Foundation

public enum LandingRules {
  public static let leadSeconds: Double = 60
  public static let wordSeconds: Double = 5
  public static let clockWidth: Double = 380
  static let clockGap: Double = 170
  static let clockInset: Double = 24

  /// The first confirmed landing of `kind` in a launch file that can take part; a landing that was called off, lost or
  /// is not confirmed yet never counts.
  public static func landing(of video: Video, file: LaunchFile?, kind: LandingKind) -> LaunchEvent? {
    guard TogetherRules.liftoff(of: video, file: file) != nil, let file else { return nil }
    return file.events.first { $0.kind == .landCatch && $0.isConfirmed && kind.owns($0.title) }
  }

  /// The event's exact time, or the liftoff the pictures line up on plus the event's seconds.
  public static func instant(of video: Video, file: LaunchFile?, kind: LandingKind) -> Date? {
    guard let liftoff = TogetherRules.liftoff(of: video, file: file),
          let event = landing(of: video, file: file, kind: kind)
    else { return nil }
    return event.exactAt ?? liftoff.addingTimeInterval(Double(event.at))
  }

  /// Boosters when every picture has one, otherwise ships when every picture has one.
  public static func kind(for videos: [Video], file: (Video) -> LaunchFile?) -> LandingKind? {
    guard videos.count >= 2 else { return nil }
    return LandingKind.allCases.first { kind in
      videos.allSatisfy { instant(of: $0, file: file($0), kind: kind) != nil }
    }
  }

  public static func offers(_ launch: LaunchEntry, kind: LandingKind) -> Bool {
    launch.landings.contains(where: kind.owns)
  }
}
