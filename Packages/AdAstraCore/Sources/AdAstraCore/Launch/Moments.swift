import Foundation

public enum VideoPlace: Sendable, Equatable {
  case position(Double)
  case date(Date)
}

public enum MomentKind: Sendable, Equatable {
  case start, liftoff, listed
  case event(EventKind)
}

public struct Moment: Sendable, Equatable, Identifiable {
  public var id: String
  public var title: String
  public var kind: MomentKind
  public var launchSeconds: Int?
  public var place: VideoPlace
  public var startPlace: VideoPlace
  public var clipBefore: Int
  public var clipAfter: Int
  public var plannedTitle: String?
  public var usesTerms = false
}

public enum Moments {
  public static let leadSeconds: Double = 10
  public static let trailSeconds: Double = 35
  /// Enough to hear the last of the count and see Starship's water system start, 17 seconds before.
  static let liftoffLeadSeconds = 20

  public static func list(from file: LaunchFile?, liveEdge: Date?, words: LaunchWords = LaunchWords()) -> [Moment] {
    list(from: file, liveEdge: liveEdge, outcomesUntil: .distantFuture, words: words)
  }

  static func list(from file: LaunchFile?, liveEdge: Date?, outcomesUntil: Date, words: LaunchWords) -> [Moment] {
    guard let file, file.status == .liftedOff, let liftoff = file.liftoffAt else { return [] }
    let start = Moment(
      id: "start", title: "Start", kind: .start, launchSeconds: nil, place: .position(0), startPlace: .position(0),
      clipBefore: LaunchEvent.defaultClipBefore, clipAfter: LaunchEvent.defaultClipAfter
    )
    let takeoff = Moment(
      id: "liftoff", title: "Liftoff", kind: .liftoff, launchSeconds: 0, place: .date(liftoff),
      startPlace: .date(liftoff.addingTimeInterval(-Double(liftoffLeadSeconds))), clipBefore: liftoffLeadSeconds,
      clipAfter: LaunchEvent.defaultClipAfter
    )
    let events = zip(file.events, eventIDs(file.events)).compactMap { event, id -> Moment? in
      guard let date = file.date(of: event), isReached(event, at: date, in: file) else { return nil }
      return eventMoment(event, id: id, date: date, outcomesUntil: outcomesUntil, words: words)
    }
    return ([start, takeoff] + events).filter { moment in
      guard case let .date(date) = moment.place, let liveEdge else { return true }
      return date <= liveEdge
    }
  }

  public static func list(from file: MomentsFile) -> [Moment] {
    file.entries.enumerated().map { index, entry in
      Moment(
        id: "moment-\(index)", title: entry.title, kind: .listed, launchSeconds: nil,
        place: .position(Double(entry.at)), startPlace: .position(max(0, Double(entry.at) - leadSeconds)),
        clipBefore: LaunchEvent.defaultClipBefore, clipAfter: LaunchEvent.defaultClipAfter
      )
    }
  }

  public static func watching(in moments: [Moment], date: Date?, position: Double) -> String? {
    moments.last { moment in
      offset(of: moment, date: date, position: position).map { (-Double(moment.clipBefore) ... trailSeconds).contains($0) }
        ?? false
    }?.id
  }

  public static func firstFocus(in moments: [Moment], date: Date?, position: Double) -> String? {
    if let watching = watching(in: moments, date: date, position: position) { return watching }
    let passed = moments.last { moment in offset(of: moment, date: date, position: position).map { $0 >= 0 } ?? false }
    return (passed ?? moments.first)?.id
  }

  private static func eventMoment(
    _ event: LaunchEvent, id: String, date: Date, outcomesUntil: Date, words: LaunchWords
  ) -> Moment? {
    var title = words.eventName(event.title)
    var planned: String?
    if event.kind == .landCatch, let outcome = event.outcome {
      guard date <= outcomesUntil, let named = words.outcomeName(outcome, for: event.title) else { return nil }
      (title, planned) = (named, title)
    }
    var moment = Moment(
      id: id, title: title, kind: .event(event.kind), launchSeconds: event.at, place: .date(date),
      startPlace: .date(date.addingTimeInterval(-Double(event.clipBefore))), clipBefore: event.clipBefore,
      clipAfter: event.clipAfter
    )
    moment.plannedTitle = planned
    moment.usesTerms = words.usesTerms
    return moment
  }

  private static func eventIDs(_ events: [LaunchEvent]) -> [String] {
    var seen: [String: Int] = [:]
    return events.map { event in
      let base = "event-\(event.kind.rawValue)-\(event.at)"
      seen[base, default: 0] += 1
      return seen[base] == 1 ? base : "\(base)-\(seen[base] ?? 0)"
    }
  }

  private static func isReached(_ event: LaunchEvent, at date: Date, in file: LaunchFile) -> Bool {
    event.kind == .landCatch ? event.isConfirmed || event.outcome != nil : file.generatedAt > date
  }

  private static func offset(of moment: Moment, date: Date?, position: Double) -> Double? {
    switch moment.place {
    case let .position(place): position - place
    case let .date(place): date.map { $0.timeIntervalSince(place) }
    }
  }
}
