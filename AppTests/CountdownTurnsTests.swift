import AdAstraCore
@testable import AdAstraTV
import XCTest

final class CountdownTurnsTests: XCTestCase {
  private struct SplitMix: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
      state &+= 0x9E37_79B9_7F4A_7C15
      var z = state
      z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
      z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
      return z ^ (z >> 31)
    }
  }

  /// The page: what is on screen, and which photos can't be shown.
  private struct Screen {
    var turns = CountdownTurns()
    var shown: CountdownImage?
    var broken: Set<String> = []
    var stills: [Video] = []
    var now = Date(timeIntervalSince1970: 0)
    var clockTurn: Int?
    /// The photos tried in this turn, with those that failed.
    var tried: [String] = []
    private var triedIn = 0

    mutating func list(_ ids: [String]) {
      let photos = ids.map { $0 == "unknown" ? nil : Photo(id: $0, url: URL(filePath: "/\($0)"), credit: "Photo: \($0)") }
      turns.refresh(photos: photos, stills: stills, shown: shown, at: now, isAvailable: { $0 == "still" })
    }

    mutating func pass(_ seconds: Double = CountdownTurns.seconds) {
      now += seconds
      turns.pass(to: now, clockTurn: clockTurn, shown: shown)
    }

    mutating func load() {
      if turns.number != triedIn { (triedIn, tried) = (turns.number, []) }
      while let picture = turns.picture, picture.id != shown?.id, tried.last != picture.id {
        tried.append(picture.id)
        if broken.contains(picture.id) { turns.loadFailed(picture, shown: shown) } else { shown = picture }
      }
      if turns.picture == nil { shown = nil }
    }

    private func canFollow(_ last: String?, in ids: [String]) -> Set<String> {
      Set(ids).subtracting(broken).subtracting([last].compactMap(\.self))
    }

    func fault(in ids: [String], last: String?, owed: String?) -> String? {
      let others = canFollow(last, in: ids)
      let name = shown?.id ?? "nothing"
      let canLoad = !canFollow(nil, in: ids).isEmpty
      if canLoad ? shown?.isPhoto != true : shown == nil && !stills.isEmpty { return "\(name) on screen" }
      if !others.isEmpty, name == last { return "\(name) again" }
      if let entry = clockTurn.map({ ids[$0 % ids.count] }), others.contains(entry), name != entry { return "\(name) out of order" }
      if let owed, name != owed { return "\(name) and not \(owed) after a skip" }
      return nil
    }

    /// After a skip, the clock's next turn and the photo the list has for it, unless too few photos are left.
    func owed(in ids: [String], last: String?) -> (turn: Int, id: String)? {
      guard let clockTurn, clockTurn > 0, shown?.id != ids[clockTurn % ids.count] else { return nil }
      let next = ids[(clockTurn - 1) % ids.count]
      let hasEnough = !canFollow(last, in: ids).subtracting([next]).isEmpty
      return hasEnough && !broken.contains(next) ? (clockTurn - 1, next) : nil
    }
  }

  func testNoPhotoHasTwoTurnsInARowWhileAnotherCanBeShown() {
    var random = SplitMix(state: 18)
    let names = ["p0", "p1", "p2", "p3", "p4", "unknown"]
    let still = Video(id: "still", kind: .broadcast, title: "", description: "", date: .distantPast, state: .ended)
    for run in 0 ..< 400 {
      var screen = Screen()
      func newList() -> [String] {
        (0 ..< Int.random(in: 1 ... 8, using: &random)).map { _ in names.randomElement(using: &random)! }
      }
      var ids = newList()
      screen.broken = run.isMultiple(of: 2) ? ["unknown"] : ["unknown", "p\(run % 5)", "p\(run % 3)"]
      screen.stills = run % 4 < 2 ? [] : [still]
      screen.clockTurn = run.isMultiple(of: 3) ? nil : 50
      screen.list(ids)
      screen.pass(0)
      screen.load()
      var last: String?
      var owed: (turn: Int, id: String)?
      for step in 0 ..< 60 {
        let number = screen.turns.number
        let ended = screen.shown?.id
        let due = owed
        owed = nil
        var isSameList = true
        switch Int.random(in: 0 ..< 8, using: &random) {
        case 0: screen.clockTurn = screen.clockTurn == nil ? Int.random(in: 0 ..< 60, using: &random) : nil
        case 1 where screen.clockTurn != nil: screen.clockTurn = Int.random(in: 0 ..< 60, using: &random)
        case 2, 3:
          ids = newList()
          isSameList = false
          screen.list(ids)
        default: screen.clockTurn = screen.clockTurn.map { $0 == 0 ? 59 : $0 - 1 }
        }
        screen.pass(screen.clockTurn == nil ? 45 : 1)
        if screen.turns.number != number { last = ended }
        let isSlow = Int.random(in: 0 ..< 6, using: &random) == 0
        if isSlow { continue }
        screen.load()

        if let fault = screen.fault(in: ids, last: last, owed: isSameList && screen.clockTurn == due?.turn ? due?.id : nil) {
          return XCTFail("\(fault): run \(run), step \(step), \(ids), clock \(screen.clockTurn ?? -1)")
        }
        owed = screen.owed(in: ids, last: last)
      }
    }
  }

  func testWithoutAClockTheStepsFollowThePlaceInTheListAndNotTheFirstEntryOfAPhoto() {
    var screen = Screen()
    screen.clockTurn = 4
    screen.list(["a", "b", "a", "c", "d"])
    screen.pass()
    screen.load()
    screen.clockTurn = nil
    let shown = (0 ..< 6).map { _ in
      screen.pass()
      screen.load()
      return screen.shown?.id
    }
    XCTAssertEqual(shown, ["c", "a", "b", "a", "d", "c"])
  }

  func testAPhotoThatFailsGivesWayToTheNextAndNoneIsTriedTwiceInATurn() {
    var screen = Screen()
    screen.broken = ["b", "c"]
    screen.clockTurn = 4
    screen.list(["d", "c", "b", "c", "a"])
    screen.pass()
    screen.load()
    XCTAssertEqual(screen.shown?.id, "a")
    screen.clockTurn = 3
    screen.pass()
    screen.load()
    XCTAssertEqual(screen.tried, ["c", "d"])
    XCTAssertEqual(screen.shown?.id, "d")

    screen.broken = ["a", "b", "c"]
    screen.clockTurn = 2
    screen.pass()
    screen.load()
    XCTAssertEqual(screen.tried, ["b", "a", "c"])
    XCTAssertEqual(screen.shown?.id, "d", "the one on screen left though no other could be loaded")
  }
}
