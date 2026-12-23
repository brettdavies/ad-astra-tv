@testable import AdAstraCore
import XCTest

private struct Step {
  let name: String
  let isFuture: Bool
  let isShortOnly: Bool
  let run: (inout SequenceWorld) -> Void

  init(_ name: String, isFuture: Bool = false, isShortOnly: Bool = false, run: @escaping (inout SequenceWorld) -> Void) {
    (self.name, self.isFuture, self.isShortOnly, self.run) = (name, isFuture, isShortOnly, run)
  }

  static func forLaunch(_ id: String) -> [Step] {
    [
      Step("slip \(id)") { $0.files[id] = $0.scheduled(id, at: ($0.files[id]?.plannedLiftoffAt ?? $0.manifest[id]?.time ?? $0.now).addingTimeInterval(1200)) },
      Step("hold \(id)") { $0.files[id] = LaunchFile(id: id, generatedAt: $0.now, status: .holding, clockCheckedAt: $0.now) },
      Step("call off \(id)") { $0.files[id] = LaunchFile(id: id, generatedAt: $0.now, status: .scrubbed) },
      Step("lift off \(id)") { $0.files[id] = LaunchFile(id: id, generatedAt: $0.now, status: .liftedOff, liftoffAt: $0.now) },
      Step("new date \(id)") {
        $0.salt += 1
        $0.manifest[id] = SequencePlan(time: $0.now.addingTimeInterval(3000 + 1000 * Double($0.salt)), precision: .minute)
      },
      Step("catch up \(id)") { $0.catchUp(id) },
      Step("date only \(id)") { $0.manifest[id]?.precision = .day },
      Step("future stamp \(id)", isFuture: true) {
        $0.files[id] = LaunchFile(id: id, generatedAt: $0.now.addingTimeInterval(10 * 86400), status: .scrubbed)
      },
      Step("far date \(id)", isShortOnly: true) { $0.manifest[id] = SequencePlan(time: $0.now.addingTimeInterval(3 * 86400), precision: .minute) },
      Step("leaves \(id)") { $0.leave(id) },
      Step("returns \(id)") { $0.comeBack(id) },
    ]
  }

  static func all() -> [Step] {
    let second = ["call off b", "new date b", "lift off b", "slip b", "hold b", "date only b", "future stamp b", "far date b"]
    return forLaunch("a") + forLaunch("b").filter { second.contains($0.name) } + [
      Step("file gone") { $0.files = [:] }, Step("31 s pass") { $0.now.addTimeInterval(31) },
      Step("a day passes") { $0.now.addTimeInterval(90000) },
    ]
  }
}

final class NextLaunchSequenceTests: XCTestCase {
  private let steps = Step.all()
  private var failures: [String: [String]] = [:]
  private var visited = 0

  private func record(_ found: [String], path: [Step]) {
    for problem in found {
      let kind = String(problem.split(separator: "(").first ?? "")
      let names = path.map(\.name)
      if names.count < failures[kind]?.count ?? .max { failures[kind] = names }
    }
  }

  private func explore(_ node: SequenceNode, path: [Step]) {
    guard path.count < (path.contains { $0.isShortOnly } ? 3 : 4) else { return }
    for step in steps {
      var child = node
      child.world.now.addTimeInterval(1)
      step.run(&child.world)
      child.world.recordSupplied()
      var reference = node
      reference.world.now = child.world.now
      reference.world.manifest = child.world.manifest
      let first = child.feed(texts: step.isFuture)
      let (second, third) = (child.feed(), child.feed())
      visited += 1
      var found = child.problems()
      if second != third { found.append("the choice keeps changing") }
      if step.isFuture, reference.feed(texts: true) != first { found.append("a future-stamped file changed the result") }
      record(found, path: path + [step])
      explore(child, path: path + [step])
    }
  }

  func testNoSequenceOfFourStepsBringsAFinishedItemBackOrMakesTheChoiceUnstable() {
    var start = SequenceNode()
    for _ in 0 ..< 3 { _ = start.feed() }
    explore(start, path: [])
    let report = failures.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.joined(separator: ", "))" }
    XCTAssertTrue(failures.isEmpty, "\(failures.count) kinds of failure, shortest sequence for each:\n" + report.joined(separator: "\n"))
    XCTAssertGreaterThan(visited, 10000)
  }
}
