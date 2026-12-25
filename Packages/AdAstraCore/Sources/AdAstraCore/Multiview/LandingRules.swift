import Foundation

public enum LandingRules {
  public static let leadSeconds: Double = 60
  public static let wordSeconds: Double = 5
  public static let clockWidth: Double = 380
  static let clockGap: Double = 170
  static let clockInset: Double = 24
  /// The exact liftoff a zero is built on is under a second past the whole-second one a moment is dated from.
  static let landingMargin: Double = 1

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
    LandingKind.allCases.first { TogetherRules.isOffered(for: videos, mode: .land($0), file: file) }
  }

  public static func offers(_ launch: LaunchEntry, kind: LandingKind) -> Bool {
    title(in: launch, kind: kind) != nil
  }

  /// The first title in a launch's `landings` that `kind` owns.
  public static func title(in launch: LaunchEntry, kind: LandingKind) -> String? {
    launch.landings.first(where: kind.owns)
  }
}
