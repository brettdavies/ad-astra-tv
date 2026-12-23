@testable import AdAstraCore
import XCTest

private struct Plan: Equatable {
  var time: Date
  var precision: PlannedPrecision
}

private struct Step {
  let name: String
  let isFuture: Bool
  let run: (inout World) -> Void

  init(_ name: String, isFuture: Bool = false, run: @escaping (inout World) -> Void) {
    (self.name, self.isFuture, self.run) = (name, isFuture, run)
  }

  static func forLaunch(_ id: String) -> [Step] {
    [
      Step("slip \(id)") { $0.files[id] = $0.scheduled(id, at: ($0.files[id]?.plannedLiftoffAt ?? $0.manifest[id]?.time ?? $0.now).addingTimeInterval(1200)) },
      Step("hold \(id)") { $0.files[id] = LaunchFile(id: id, generatedAt: $0.now, status: .holding, clockCheckedAt: $0.now) },
      Step("call off \(id)") { $0.files[id] = LaunchFile(id: id, generatedAt: $0.now, status: .scrubbed) },
      Step("lift off \(id)") { $0.files[id] = LaunchFile(id: id, generatedAt: $0.now, status: .liftedOff, liftoffAt: $0.now) },
      Step("new date \(id)") {
        $0.salt += 1
        $0.manifest[id] = Plan(time: $0.now.addingTimeInterval(3000 + 1000 * Double($0.salt)), precision: .minute)
      },
      Step("catch up \(id)") { if let time = $0.files[id]?.plannedLiftoffAt { $0.manifest[id]?.time = time } },
      Step("date only \(id)") { $0.manifest[id]?.precision = .day },
      Step("future stamp \(id)", isFuture: true) {
        $0.files[id] = LaunchFile(id: id, generatedAt: $0.now.addingTimeInterval(86400), status: .scrubbed)
      },
    ]
  }

  static func all() -> [Step] {
    forLaunch("a") + forLaunch("b").filter { ["call off b", "new date b", "lift off b", "slip b", "hold b", "date only b", "future stamp b"].contains($0.name) } + [
      Step("file gone") { $0.files = [:] }, Step("31 s pass") { $0.now.addTimeInterval(31) },
      Step("a day passes") { $0.now.addTimeInterval(90000) },
    ]
  }
}

private struct World {
  var now = NextFixture.now
  var manifest = ["a": Plan(time: NextFixture.now.addingTimeInterval(600), precision: .minute),
                  "b": Plan(time: NextFixture.now.addingTimeInterval(900), precision: .minute)]
  var files: [String: LaunchFile] = [:]
  var salt = 0

  init() {
    for id in manifest.keys.sorted() { files[id] = scheduled(id, at: manifest[id]?.time ?? now) }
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
}

private struct Ending {
  var stamp: Date
  var known: Set<Date>
  var renewed = false
}

private struct Outputs: Equatable {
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

private struct Node {
  static let calendar = NextFixture.calendar()
  var world = World()
  var next = NextLaunch()
  var endings: [String: Ending] = [:]
  var fileTimes: [String: Date] = [:]

  func isSpent(_ id: String) -> Bool { endings[id].map { !$0.renewed } ?? false }

  mutating func observe() {
    for (id, plan) in world.manifest where endings[id]?.known.contains(plan.time) == false { endings[id]?.renewed = true }
    guard let id = next.launchID, let file = world.files[id],
          StampFreshness.isFresh(file.generatedAt, within: .infinity, now: world.now)
    else { return }
    if file.status == .scheduled || file.status == .holding, file.generatedAt > endings[id]?.stamp ?? .distantPast {
      endings[id]?.renewed = true
    }
    if let time = file.plannedLiftoffAt {
      fileTimes[id] = time
      if endings[id]?.known.contains(time) == false { endings[id]?.renewed = true }
    }
    if file.status == .scrubbed || file.status == .liftedOff, file.generatedAt > endings[id]?.stamp ?? .distantPast {
      let known = [world.manifest[id]?.time, fileTimes[id]].compactMap(\.self)
      endings[id] = Ending(stamp: file.generatedAt, known: Set(known))
    }
  }

  mutating func feed(texts: Bool = false) -> Outputs {
    observe()
    let file = next.launchID.flatMap { world.files[$0] }
    next.update(catalog: world.catalog, file: file, now: world.now, calendar: Self.calendar)
    return Outputs(next, world.now, Self.calendar, texts: texts)
  }

  func problems() -> [String] {
    var found: [String] = []
    if let id = next.launchID, isSpent(id) {
      let state = next.state(now: world.now, calendar: Self.calendar)
      if state != .none, state != .calledOff { found.append("\(id) is over but shows \(state)") }
      if next.startsAutomatically(now: world.now) { found.append("\(id) is over but starts automatically") }
    }
    if next.launchID == nil {
      for (id, plan) in world.manifest where !isSpent(id) {
        let ahead = plan.time > world.now || (plan.precision == .day && Self.calendar.isDate(world.now, inSameDayAs: plan.time))
        if ahead { found.append("\(id) is eligible but nothing is chosen") }
      }
    }
    return found
  }
}

final class NextLaunchSequenceTests: XCTestCase {
  private let steps = Step.all()
  private var failures: [String] = []
  private var visited = 0

  private func explore(_ node: Node, path: [Step]) {
    guard path.count < 4 else { return }
    for step in steps {
      var child = node
      child.world.now.addTimeInterval(1)
      step.run(&child.world)
      var reference = node
      reference.world.now = child.world.now
      reference.world.manifest = child.world.manifest
      let first = child.feed(texts: step.isFuture)
      let (second, third) = (child.feed(), child.feed())
      visited += 1
      var found = child.problems()
      if second != third { found.append("the choice keeps changing: \(second.launchID ?? "-") then \(third.launchID ?? "-")") }
      if step.isFuture {
        let expected = reference.feed(texts: true)
        if expected != first { found.append("a future-stamped file changed the result: \(first) instead of \(expected)") }
      }
      if !found.isEmpty, failures.count < 8 { failures.append("\((path + [step]).map(\.name).joined(separator: ", ")): \(found.joined(separator: "; "))") }
      explore(child, path: path + [step])
    }
  }

  func testNoSequenceOfFourStepsBringsAFinishedItemBackOrMakesTheChoiceUnstable() {
    var start = Node()
    for _ in 0 ..< 3 { _ = start.feed() }
    let began = ContinuousClock.now
    explore(start, path: [])
    let seconds = began.duration(to: .now) / .seconds(1)
    XCTAssertTrue(failures.isEmpty, "\(failures.count) failing sequences, first:\n" + failures.joined(separator: "\n"))
    XCTAssertGreaterThan(visited, 10000)
    XCTAssertLessThan(seconds, 5, "took \(seconds) s for \(visited) sequences")
  }
}
