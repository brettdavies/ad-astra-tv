import Foundation

public struct NextLaunch: Sendable, Equatable {
  public static let manifestLifetime: Double = 600
  public static let daysFrom: Double = 86400
  public static let startsUntilAfter: Double = 3600

  public enum State: Sendable, Equatable {
    case none
    case dateOnly(Date)
    case days(Int, planned: Date)
    case ticking(remaining: Double, planned: Date)
    case comingUp(planned: Date)
    case hold
    case calledOff
    case clockOld(planned: Date)
    case passed
  }

  private struct Dismissal: Sendable, Equatable {
    let entryPlanned: Date?
    let calledOffAt: Date?
  }

  private struct CalledOff: Sendable, Equatable {
    let entryPlanned: Date?
  }

  public private(set) var launchID: String?
  public private(set) var movedFrom: Date?
  private var planned: Date?
  private var precision: PlannedPrecision?
  private var file: LaunchFile?
  private var seenEntryPlanned: Date?
  private var calledOff: CalledOff?
  private var manifestGeneratedAt: Date?
  private var dismissed: [String: Dismissal] = [:]

  public init() {}

  public mutating func update(catalog: Catalog, file launchFile: LaunchFile?, now: Date) {
    manifestGeneratedAt = catalog.generatedAt
    dismissed = dismissed.filter { id, _ in catalog.launches.contains { $0.id == id } }
    if let id = launchID { keepOrDismiss(id, catalog: catalog, file: launchFile, now: now) }
    if launchID == nil { choose(from: catalog, now: now) }
    guard let id = launchID, let entry = catalog.launches.first(where: { $0.id == id }) else { return }
    file = accepted(launchFile, for: id)
    if file?.status == .scrubbed, calledOff == nil {
      calledOff = CalledOff(entryPlanned: seenEntryPlanned ?? entry.plannedLiftoffAt)
    }
    follow(entry)
  }

  public func state(now: Date, calendar: Calendar) -> State {
    guard launchID != nil else { return .none }
    switch file?.status {
    case .liftedOff: return .none
    case .scrubbed: return file?.showsCalledOff(now: now) == true ? .calledOff : .none
    case .holding where file?.clockIsFresh(now: now) == true: return .hold
    default: break
    }
    guard let planned else { return .none }
    let remaining = planned.timeIntervalSince(now)
    if precision == .day {
      return remaining >= 0 || calendar.isDate(now, inSameDayAs: planned) ? .dateOnly(planned) : .passed
    }
    guard remaining >= 0 else { return .passed }
    if let days = wholeDays(from: now, to: planned, calendar: calendar) { return .days(days, planned: planned) }
    guard isClockTrusted(now: now, remaining: remaining) else { return .clockOld(planned: planned) }
    return remaining > LaunchFile.comingUpSeconds
      ? .ticking(remaining: remaining, planned: planned) : .comingUp(planned: planned)
  }

  public func startsAutomatically(now: Date) -> Bool {
    guard launchID != nil, precision == .minute, let planned else { return false }
    if let status = file?.status, status == .scrubbed || status == .liftedOff { return false }
    return now.timeIntervalSince(planned) <= Self.startsUntilAfter
  }

  public func buttonText(now: Date, calendar: Calendar) -> String? {
    guard launchID != nil, let planned else { return nil }
    let when =
      precision == .day
        ? LaunchDateText.day(planned, calendar: calendar) : LaunchDateText.button(planned, now: now, calendar: calendar)
    return "Next Launch, \(when)"
  }

  public func plannedLine(now: Date, calendar: Calendar) -> String? {
    guard launchID != nil, precision == .minute, let planned else { return nil }
    var line = "Planned for \(LaunchDateText.planned(planned, now: now, calendar: calendar))"
    if let movedFrom {
      let was =
        calendar.isDate(movedFrom, inSameDayAs: planned)
          ? LaunchDateText.time(movedFrom, calendar: calendar)
          : LaunchDateText.planned(movedFrom, now: now, calendar: calendar)
      line += ", moved from \(was)"
    }
    return line
  }

  private mutating func keepOrDismiss(_ id: String, catalog: Catalog, file incoming: LaunchFile?, now: Date) {
    let entry = catalog.launches.first { $0.id == id }
    let current = accepted(incoming, for: id)
    let liftedOff = current?.status == .liftedOff
    let expired = current.map { $0.status == .scrubbed && !$0.showsCalledOff(now: now) } ?? false
    if liftedOff || expired {
      dismissed[id] = Dismissal(
        entryPlanned: expired ? (calledOff?.entryPlanned ?? entry?.plannedLiftoffAt) : entry?.plannedLiftoffAt,
        calledOffAt: expired ? current?.generatedAt : nil
      )
    }
    guard entry == nil || liftedOff || expired else { return }
    (launchID, planned, precision, movedFrom, file) = (nil, nil, nil, nil, nil)
    (seenEntryPlanned, calledOff) = (nil, nil)
  }

  private mutating func choose(from catalog: Catalog, now: Date) {
    let next = catalog.launches.filter { entry in
      guard let time = entry.plannedLiftoffAt, Self.isAhead(entry, time: time, now: now) else { return false }
      return dismissed[entry.id]?.entryPlanned != time
    }.min { ($0.plannedLiftoffAt ?? .distantFuture) < ($1.plannedLiftoffAt ?? .distantFuture) }
    launchID = next?.id
  }

  private func accepted(_ incoming: LaunchFile?, for id: String) -> LaunchFile? {
    guard let incoming, incoming.id == id else { return file?.status == .scrubbed ? file : nil }
    if incoming.status == .scrubbed, let past = dismissed[id]?.calledOffAt, incoming.generatedAt <= past { return nil }
    return incoming
  }

  private mutating func follow(_ entry: LaunchEntry) {
    defer { seenEntryPlanned = entry.plannedLiftoffAt }
    let next: (time: Date, precision: PlannedPrecision?)? = if let time = file?.plannedLiftoffAt {
      (time, file?.plannedPrecision)
    } else if let planned, entry.plannedLiftoffAt == seenEntryPlanned {
      (planned, precision)
    } else {
      entry.plannedLiftoffAt.map { ($0, entry.plannedPrecision) }
    }
    guard let next else { return }
    if let old = planned, precision == .minute, next.precision == .minute, !Self.sameMinute(old, next.time) {
      movedFrom = old
    }
    (planned, precision) = (next.time, next.precision)
  }

  private func isClockTrusted(now: Date, remaining: Double) -> Bool {
    guard let manifestGeneratedAt,
          StampFreshness.isFresh(manifestGeneratedAt, within: Self.manifestLifetime, now: now)
    else { return false }
    if file?.status == .holding { return false }
    guard remaining <= LaunchFile.countdownWindow else { return true }
    guard let file else { return false }
    return file.isUpdated(within: LaunchFile.freshSeconds, now: now) && file.clockIsFresh(now: now)
  }

  private static func isAhead(_ entry: LaunchEntry, time: Date, now: Date) -> Bool {
    time > now || (entry.plannedPrecision == .day && now.timeIntervalSince(time) < daysFrom)
  }

  private static func sameMinute(_ lhs: Date, _ rhs: Date) -> Bool {
    (lhs.timeIntervalSince1970 / 60).rounded(.down) == (rhs.timeIntervalSince1970 / 60).rounded(.down)
  }

  private func wholeDays(from now: Date, to planned: Date, calendar: Calendar) -> Int? {
    guard planned.timeIntervalSince(now) >= Self.daysFrom, file?.status != .holding else { return nil }
    let start = calendar.startOfDay(for: now)
    let days = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: planned)).day
    return days.flatMap { $0 >= 1 ? $0 : nil }
  }
}
