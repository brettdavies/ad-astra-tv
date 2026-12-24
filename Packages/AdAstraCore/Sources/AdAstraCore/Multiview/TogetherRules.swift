import Foundation

public struct TitleInsets: Sendable, Equatable {
  public let leading: Double
  public let trailing: Double

  public init(leading: Double, trailing: Double) {
    self.leading = leading
    self.trailing = trailing
  }
}

public enum TogetherRules {
  public static let clockWidth: Double = 200
  public static let clockHeight: Double = 46
  static let clockGap: Double = 80

  public static let leadSeconds: Double = 30
  public static let nameSeconds: Double = 20
  static let momentMargin: Double = 1

  public static func liftoff(of video: Video, file: LaunchFile?) -> Date? {
    guard !video.isLive, video.launchID != nil, let file, file.status == .liftedOff else { return nil }
    return file.liftoffExactAt ?? file.liftoffAt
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

  /// A moment's launch clock: its own date from the picture's zero, and 0 for liftoff itself.
  static func clock(of moment: Moment, zero: Date) -> Double? {
    if moment.kind == .liftoff { return 0 }
    guard moment.launchSeconds != nil, case let .date(date) = moment.place else { return nil }
    return clock(of: date, liftoff: zero)
  }

  /// The earliest moment more than ten seconds ahead of the clock, plus a second so a second press moves on.
  public static func nextMoment(after clock: Double, in pictures: [(zero: Date, moments: [Moment])]) -> Double? {
    pictures
      .flatMap { picture in picture.moments.compactMap { Self.clock(of: $0, zero: picture.zero) } }
      .filter { $0 - clock > Moments.leadSeconds + momentMargin }
      .min()
  }

  public static func target(forMoment seconds: Double) -> Double {
    seconds - Moments.leadSeconds
  }

  public static func name(at clock: Double, in moments: [Moment], zero: Date) -> String? {
    moments
      .compactMap { moment in Self.clock(of: moment, zero: zero).map { (moment, $0) } }
      .filter { _, at in at <= clock && clock < at + nameSeconds }
      .max { $0.1 < $1.1 }?.0.plannedName
  }

  public static func candidates(in catalog: Catalog, showing: [String], now: Date) -> [Video] {
    let addresses = Set(catalog.launches.filter { $0.url != nil }.map(\.id))
    let past = VideoList.videos(in: catalog, filters: VideoFilters(), now: now).filter { video in
      !video.isLive && !showing.contains(video.id) && video.launchID.map(addresses.contains) == true
    }
    return Array(past.prefix(ControlRules.rowLimit))
  }

  public static func clockFrame(forPictures count: Int, strip: Double) -> TileRect {
    let frames = TileLayout.frames(forPictures: max(2, count), strip: strip)
    guard let first = frames.first else { return TileRect(x: 0, y: 0, width: clockWidth, height: clockHeight) }
    let picture = first.picture
    let centre = count == 3 ? picture.x + picture.width / 2 : 960
    let top: Double =
      switch count {
      case 3: first.title.maxY + 26
      case 4: first.title.y + first.strip / 2 - clockHeight / 2
      default: first.title.maxY + 40
      }
    return TileRect(x: centre - clockWidth / 2, y: top, width: clockWidth, height: clockHeight)
  }

  public static func titleInsets(forPicture index: Int, ofPictures count: Int) -> TitleInsets {
    guard count >= TileLayout.maxPictures else { return TitleInsets(leading: 0, trailing: 0) }
    return index % 2 == 0 ? TitleInsets(leading: 0, trailing: clockGap) : TitleInsets(leading: clockGap, trailing: 0)
  }
}
