@testable import AdAstraCore
import Foundation

struct SequencePlan: Equatable {
  var time: Date
  var precision: PlannedPrecision
}

struct SequenceWorld {
  var now = NextFixture.now
  var manifest = [
    "a": SequencePlan(time: NextFixture.now.addingTimeInterval(600), precision: .minute),
    "b": SequencePlan(time: NextFixture.now.addingTimeInterval(900), precision: .minute),
  ]
  var files: [String: LaunchFile] = [:]
  var away: [String: SequencePlan] = [:]
  var salt = 0
  private(set) var supplied: [String: Set<Date>] = [:]
  private(set) var fileLog: [String: [Date]] = [:]

  init() {
    for id in manifest.keys.sorted() { files[id] = scheduled(id, at: manifest[id]?.time ?? now) }
    recordSupplied()
  }

  var catalog: Catalog {
    let entries = manifest.sorted { $0.key < $1.key }.map {
      LaunchEntry(id: $0.key, title: $0.key, plannedLiftoffAt: $0.value.time, plannedPrecision: $0.value.precision)
    }
    return Catalog(generatedAt: now.addingTimeInterval(-30), refreshSeconds: 60, videos: [], launches: entries)
  }

  func scheduled(_ id: String, at time: Date) -> LaunchFile {
    LaunchFile(
      id: id, generatedAt: now, status: .scheduled, plannedLiftoffAt: time, plannedPrecision: .minute,
      clockCheckedAt: now
    )
  }

  mutating func recordSupplied() {
    for (id, plan) in manifest { supplied[id, default: []].insert(plan.time) }
    for (id, file) in files {
      guard let time = file.plannedLiftoffAt else { continue }
      supplied[id, default: []].insert(time)
      if fileLog[id]?.last != time { fileLog[id, default: []].append(time) }
    }
  }

  mutating func catchUp(_ id: String) {
    let log = fileLog[id] ?? []
    guard let current = manifest[id]?.time else { return }
    let index = log.firstIndex(of: current).map { $0 + 1 } ?? 0
    if log.indices.contains(index) { manifest[id]?.time = log[index] }
  }

  mutating func leave(_ id: String) {
    if let plan = manifest.removeValue(forKey: id) { away[id] = plan }
  }

  mutating func comeBack(_ id: String) {
    guard manifest[id] == nil, let plan = away.removeValue(forKey: id) else { return }
    manifest[id] = plan
  }
}

struct SequenceEnding {
  var stamp: Date
  var known: Set<Date>
  var renewed = false
  var renewedByFile = false
}

struct SequenceOutputs: Equatable {
  let launchID: String?
  let state: NextLaunch.State
  let starts: Bool
  let button: String?
  let line: String?
  let moved: Date?

  init(_ next: NextLaunch, _ now: Date, _ calendar: Calendar, texts: Bool) {
    (launchID, moved) = (next.launchID, next.movedFrom)
    state = next.state(now: now, calendar: calendar)
    starts = next.startsAutomatically(now: now)
    button = texts ? next.buttonText(now: now, calendar: calendar) : nil
    line = texts ? next.plannedLine(now: now, calendar: calendar) : nil
  }
}

struct SequenceNode {
  static let calendar = NextFixture.calendar()
  var world = SequenceWorld()
  var next = NextLaunch()
  var endings: [String: SequenceEnding] = [:]

  func isSpent(_ id: String) -> Bool { endings[id].map { !$0.renewed } ?? false }

  func isBlocked(_ id: String, at time: Date) -> Bool {
    endings[id].map { !$0.renewedByFile && $0.known.contains(time) } ?? false
  }

  private mutating func observe(_ file: LaunchFile?) {
    if let file, StampFreshness.isFresh(file.generatedAt, within: .infinity, now: world.now) {
      let isEnding = file.status == .scrubbed || file.status == .liftedOff
      let isNewer = file.generatedAt > endings[file.id]?.stamp ?? .distantPast
      if !isEnding, isNewer { endings[file.id]?.renewed = true; endings[file.id]?.renewedByFile = true }
      let isSeen = file.id == next.launchID || endings[file.id] != nil
      let isOld = isNoNews(file)
      if isEnding, isNewer, isSeen, !isOld {
        endings[file.id] = SequenceEnding(stamp: file.generatedAt, known: world.supplied[file.id] ?? [])
      }
    }
    for (id, plan) in world.manifest where endings[id]?.known.contains(plan.time) == false {
      endings[id]?.renewed = true
    }
  }

  private func isNoNews(_ ending: LaunchFile) -> Bool {
    let aDay = 86400.0
    guard world.now.timeIntervalSince(ending.generatedAt) >= aDay else { return false }
    guard ending.id == next.launchID, let planned = world.manifest[ending.id]?.time else { return true }
    return planned.timeIntervalSince(ending.generatedAt) >= aDay
  }

  private mutating func offer(_ id: String?) {
    let file = id.flatMap { world.files[$0] }
    observe(file)
    next.update(catalog: world.catalog, file: file, now: world.now, calendar: Self.calendar)
  }

  mutating func feed(texts: Bool = false) -> SequenceOutputs {
    for id in endings.keys.sorted() where id != next.launchID && world.files[id] != nil { offer(id) }
    var chosen = next.launchID
    offer(chosen)
    for _ in 0 ..< 3 where next.launchID != chosen {
      chosen = next.launchID
      offer(chosen)
    }
    return SequenceOutputs(next, world.now, Self.calendar, texts: texts)
  }

  private func isEligible(_ id: String, _ plan: SequencePlan) -> Bool {
    let day = plan.precision == .day && Self.calendar.isDate(world.now, inSameDayAs: plan.time)
    return (plan.time > world.now || day) && !isBlocked(id, at: plan.time)
  }

  private func isMoreThanADayAway(_ state: NextLaunch.State) -> Bool {
    let aDay = 86400.0
    switch state {
    case let .dateOnly(planned): return Self.calendar.startOfDay(for: planned).timeIntervalSince(world.now) > aDay
    case let .days(_, planned), let .ticking(_, planned), let .comingUp(planned), let .clockOld(planned):
      return planned.timeIntervalSince(world.now) > aDay
    default: return false
    }
  }

  func problems() -> [String] {
    var found: [String] = []
    if let id = next.launchID, isSpent(id) {
      let state = next.state(now: world.now, calendar: Self.calendar)
      if state != .none, state != .calledOff { found.append("\(id) is over but shows \(state)") }
      if next.startsAutomatically(now: world.now) { found.append("\(id) is over but starts automatically") }
    }
    if let id = next.launchID, let key = world.manifest[id]?.time, isMoreThanADayAway(next.state(now: world.now, calendar: Self.calendar)) {
      for (other, plan) in world.manifest where other != id && plan.time < key && isEligible(other, plan) {
        found.append("\(other) is sooner than the chosen \(id) but is not chosen")
      }
    }
    if next.launchID == nil {
      for (id, plan) in world.manifest where isEligible(id, plan) { found.append("\(id) is eligible but nothing is chosen") }
    }
    return found
  }
}
