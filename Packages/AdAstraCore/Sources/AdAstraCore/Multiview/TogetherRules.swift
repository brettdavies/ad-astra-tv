import Foundation

public struct TitleInsets: Sendable, Equatable {
  public let leading: Double
  public let trailing: Double

  public init(leading: Double, trailing: Double) {
    self.leading = leading
    self.trailing = trailing
  }
}

public enum MomentFit: Sendable, Equatable {
  case whole, cutName(to: Double), nameOnly
}

public enum TogetherRules {
  public static let clockWidth: Double = 200
  public static let clockHeight: Double = 46
  static let clockGap: Double = 80
  static let hintGap: Double = 200
  static let splitHintGap: Double = 130

  public static let leadSeconds: Double = 30
  public static let nameSeconds: Double = 20
  public static let nameFloor: Double = 200
  static let momentMargin: Double = 1

  public static func liftoff(of video: Video, file: LaunchFile?) -> Date? {
    guard !video.isLive, video.launchID != nil, let file, file.status == .liftedOff else { return nil }
    return file.liftoffExactAt ?? file.liftoffAt
  }

  public static func zero(of video: Video, file: LaunchFile?, mode: TogetherMode) -> Date? {
    switch mode {
    case .launch: liftoff(of: video, file: file)
    case let .land(kind): LandingRules.instant(of: video, file: file, kind: kind)
    }
  }

  /// Whether a mode may be offered for this video: it can be lined up, and the time it is lined up on is signed off.
  public static func takesPart(_ video: Video, file: LaunchFile?, mode: TogetherMode) -> Bool {
    guard zero(of: video, file: file, mode: mode) != nil else { return false }
    return switch mode {
    case .launch: file?.isLiftoffSignedOff == true
    case let .land(kind): LandingRules.landing(of: video, file: file, kind: kind)?.isSignedOff == true
    }
  }

  public static func isOffered(for videos: [Video], mode: TogetherMode = .launch, file: (Video) -> LaunchFile?) -> Bool {
    videos.count >= 2 && videos.allSatisfy { takesPart($0, file: file($0), mode: mode) }
  }

  public static func clock(of date: Date, liftoff: Date) -> Double {
    date.timeIntervalSince(liftoff)
  }

  /// The clock every picture starts at: 30 seconds before liftoff, or 60 before a landing, or the start of the
  /// shortest lead-in.
  public static func startClock(leadIns: [Double], mode: TogetherMode = .launch) -> Double {
    let lead = mode == .launch ? leadSeconds : LandingRules.leadSeconds
    return max(-lead, -(leadIns.min() ?? .infinity))
  }

  public static func startPlace(position: Double, date: Date, target: Date) -> Double {
    position + target.timeIntervalSince(date)
  }

  public static func isPast(place: Double, duration: Double?) -> Bool {
    duration.map { place >= $0 } ?? false
  }

  /// A moment's clock: its own date from the picture's zero, 0 for liftoff itself when liftoff is the zero, and 0 for
  /// a landing that sits within `LandingRules.landingMargin` of a landing zero.
  static func clock(of moment: Moment, zero: Date, mode: TogetherMode = .launch) -> Double? {
    if moment.kind == .liftoff, mode == .launch { return 0 }
    guard moment.launchSeconds != nil, case let .date(date) = moment.place else { return nil }
    let seconds = clock(of: date, liftoff: zero)
    if mode.landingKind != nil, moment.kind == .event(.landCatch), abs(seconds) < LandingRules.landingMargin { return 0 }
    return seconds
  }

  /// Where the next moment starts, its own lead before it: the earliest start more than a second ahead, so that every
  /// press moves on.
  public static func nextMoment(
    after clock: Double, in pictures: [(zero: Date, moments: [Moment])], mode: TogetherMode = .launch
  ) -> Double? {
    pictures
      .flatMap { picture in starts(of: picture.moments, zero: picture.zero, mode: mode).map(\.start) }
      .filter { $0 - clock > momentMargin }
      .min()
  }

  /// The clock of the event itself for a start that `nextMoment` gave.
  public static func event(
    startingAt start: Double, in pictures: [(zero: Date, moments: [Moment])], mode: TogetherMode = .launch
  ) -> Double? {
    pictures
      .flatMap { picture in starts(of: picture.moments, zero: picture.zero, mode: mode) }
      .filter { $0.start == start }
      .map { $0.start + Double($0.moment.clipBefore) }
      .min()
  }

  private static func starts(
    of moments: [Moment], zero: Date, mode: TogetherMode
  ) -> [(moment: Moment, start: Double)] {
    moments.compactMap { moment in
      Self.clock(of: moment, zero: zero, mode: mode).map { (moment, $0 - Double(moment.clipBefore)) }
    }
  }

  /// The event follows the name; when both do not fit the name is cut down to `nameFloor` (or its own width, when
  /// shorter) and then the event leaves. At the largest text only the name shows.
  public static func momentFit(name: Double, event: Double, room: Double, gap: Double, largestText: Bool) -> MomentFit {
    if largestText { return .nameOnly }
    if name + gap + event <= room { return .whole }
    let cut = room - gap - event
    return cut >= min(nameFloor, name) ? .cutName(to: cut) : .nameOnly
  }

  public static func clockText(_ seconds: Double, mode: TogetherMode, usesTerms: Bool) -> String {
    guard mode == .launch else { return LaunchClock.landingText(seconds) }
    return usesTerms ? LaunchClock.text(seconds) : LaunchClock.liftoffText(seconds)
  }

  /// "T-0:24" takes far less room than "Liftoff in 0:24" or "Landing in 0:24".
  private static func isShort(_ mode: TogetherMode, _ usesTerms: Bool) -> Bool { mode == .launch && usesTerms }

  public static func clockSpoken(_ seconds: Double, mode: TogetherMode, usesTerms: Bool) -> String {
    guard mode == .launch else { return LaunchClock.landingSpoken(seconds) }
    return usesTerms ? LaunchClock.spoken(seconds) : LaunchClock.liftoffSpoken(seconds)
  }

  public static func name(at clock: Double, in moments: [Moment], zero: Date, mode: TogetherMode = .launch) -> String? {
    moments
      .compactMap { moment in Self.clock(of: moment, zero: zero, mode: mode).map { (moment, $0) } }
      .filter { _, at in at <= clock && clock < at + nameSeconds }
      .max { $0.1 < $1.1 }?.0.plannedName
  }

  /// The event whose start a press on Next Moment went to, until it happens. One that starts up to a second later counts
  /// too, as the next press passes over it.
  public static func comingName(
    at clock: Double, jumpedTo start: Double?, in moments: [Moment], zero: Date, mode: TogetherMode = .launch
  ) -> String? {
    guard let start, clock >= start - momentMargin else { return nil }
    return starts(of: moments, zero: zero, mode: mode)
      .filter { moment, begins in
        clock < begins + Double(moment.clipBefore) && (start ... start + momentMargin).contains(begins)
      }
      .min { ($0.start, $0.moment.clipBefore) < ($1.start, $1.moment.clipBefore) }?.moment.plannedName
  }

  /// Launch Together keeps launches whose liftoff is signed off, and a landing keeps those whose Catalog entry names
  /// its kind. Both are decided before the limit is applied.
  public static func candidates(
    in catalog: Catalog, showing: [String], now: Date, mode: TogetherMode = .launch
  ) -> [Video] {
    let addresses = Set(
      catalog.launches.filter { launch in
        launch.url != nil && (mode.landingKind.map { LandingRules.offers(launch, kind: $0) } ?? launch.isLiftoffSignedOff)
      }.map(\.id)
    )
    let past = VideoList.videos(in: catalog, now: now).filter { video in
      !video.isLive && !showing.contains(video.id) && video.launchID.map(addresses.contains) == true
    }
    return Array(past.prefix(ControlRules.rowLimit))
  }

  public static func clockFrame(forPictures count: Int, strip: Double, mode: TogetherMode, usesTerms: Bool) -> TileRect {
    let width = isShort(mode, usesTerms) ? clockWidth : LandingRules.clockWidth
    let frames = TileLayout.frames(forPictures: max(2, count), strip: strip)
    guard let first = frames.first else { return TileRect(x: 0, y: 0, width: width, height: clockHeight) }
    let top: Double =
      switch count {
      case 3: first.title.maxY + 26
      case 4: first.title.y + first.strip / 2 - clockHeight / 2
      default: first.title.maxY + 40
      }
    return TileRect(x: 960 - width / 2, y: top, width: width, height: clockHeight)
  }

  /// Space kept clear on each side of the clock's text inside its frame.
  public static func clockInset(mode: TogetherMode, usesTerms: Bool) -> Double {
    isShort(mode, usesTerms) ? 0 : LandingRules.clockInset
  }

  /// Space a title leaves free on the side facing the middle of a four-picture split. The upper row's clock sits
  /// between its titles; the lower row leaves room for the hint, clock or not.
  /// A nil `mode` means no clock is on.
  public static func titleInsets(
    forPicture index: Int, ofPictures count: Int, strip: Double = TileLayout.titleHeight, mode: TogetherMode?, usesTerms: Bool
  ) -> TitleInsets {
    guard count >= TileLayout.maxPictures else { return TitleInsets(leading: 0, trailing: 0) }
    let gap = index >= 2 ? hintGap(strip: strip) : clockGap(mode: mode, usesTerms: usesTerms)
    return index % 2 == 0 ? TitleInsets(leading: 0, trailing: gap) : TitleInsets(leading: gap, trailing: 0)
  }

  /// One label needs less room than the pair.
  static func hintGap(strip: Double) -> Double {
    TileLayout.splitsHint(forPictures: TileLayout.maxPictures, strip: strip) ? splitHintGap : hintGap
  }

  private static func clockGap(mode: TogetherMode?, usesTerms: Bool) -> Double {
    guard let mode else { return 0 }
    return isShort(mode, usesTerms) ? clockGap : LandingRules.clockGap
  }
}
