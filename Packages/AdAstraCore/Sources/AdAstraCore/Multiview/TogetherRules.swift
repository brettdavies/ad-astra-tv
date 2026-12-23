import Foundation

public enum TogetherRules {
  public static let leadSeconds: Double = 30
  public static let nameSeconds: Double = 20
  static let momentMargin: Double = 1

  public static func liftoff(of video: Video, file: LaunchFile?) -> Date? {
    guard !video.isLive, video.launchID != nil, let file, file.status == .liftedOff else { return nil }
    return file.liftoffAt
  }

  public static func isOffered(for videos: [Video], file: (Video) -> LaunchFile?) -> Bool {
    videos.count >= 2 && videos.allSatisfy { liftoff(of: $0, file: file($0)) != nil }
  }

  public static func clock(of date: Date, liftoff: Date) -> Double {
    date.timeIntervalSince(liftoff)
  }

  /// The launch clock every picture starts at: 30 seconds before liftoff, or the start of the shortest lead-in.
  public static func startClock(leadIns: [Double]) -> Double {
    max(-leadSeconds, -(leadIns.min() ?? .infinity))
  }

  public static func startPlace(position: Double, date: Date, target: Date) -> Double {
    position + target.timeIntervalSince(date)
  }

  public static func isPast(place: Double, duration: Double?) -> Bool {
    duration.map { place >= $0 } ?? false
  }

  /// The earliest moment more than ten seconds ahead of the clock, plus a second so a second press moves on.
  public static func nextMoment(after clock: Double, in lists: [[Moment]]) -> Double? {
    lists.flatMap(\.self)
      .compactMap { $0.launchSeconds.map(Double.init) }
      .filter { $0 - clock > Moments.leadSeconds + momentMargin }
      .min()
  }

  public static func target(forMoment seconds: Double) -> Double {
    seconds - Moments.leadSeconds
  }

  public static func name(at clock: Double, in moments: [Moment]) -> String? {
    moments
      .compactMap { moment in moment.launchSeconds.map { (moment, Double($0)) } }
      .filter { _, at in at <= clock && clock < at + nameSeconds }
      .max { $0.1 < $1.1 }?.0.title
  }

  public static func candidates(in catalog: Catalog, showing: [String], now: Date) -> [Video] {
    let addresses = Set(catalog.launches.filter { $0.url != nil }.map(\.id))
    let past = VideoList.videos(in: catalog, filters: VideoFilters(), now: now).filter { video in
      !video.isLive && !showing.contains(video.id) && video.launchID.map(addresses.contains) == true
    }
    return Array(past.prefix(ControlRules.rowLimit))
  }
}
