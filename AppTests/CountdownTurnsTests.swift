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

  /// The page: what is on screen, and which photos can't be loaded.
  private struct Screen {
    var turns = CountdownTurns()
    var shown: CountdownImage?
    var broken: Set<String> = []
    var now = Date(timeIntervalSince1970: 0)
    var clockTurn: Int?
    /// The photos tried in this turn, with those that failed.
    var tried: [String] = []
    private var triedIn = 0

    mutating func list(_ ids: [String]) {
      let photos = ids.map { Photo(id: $0, url: URL(filePath: "/\($0)"), credit: "Photo: \($0)") }
      turns.refresh(photos: photos, stills: [], shown: shown, at: now, isAvailable: { _ in false })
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
    }
  }

  func testNoPhotoHasTwoTurnsInARowWhileAnotherCanBeShown() {
    var random = SplitMix(state: 18)
    for run in 0 ..< 400 {
      var screen = Screen()
      func newList() -> [String] {
        (0 ..< Int.random(in: 1 ... 8, using: &random)).map { _ in "p\(Int.random(in: 0 ..< 5, using: &random))" }
      }
      var ids = newList()
      screen.broken = run.isMultiple(of: 2) ? [] : ["p\(run % 5)"]
      screen.clockTurn = run.isMultiple(of: 3) ? nil : 50
      screen.list(ids)
      screen.pass(0)
      screen.load()
      var last: String?
      for step in 0 ..< 60 {
        let number = screen.turns.number
        let ended = screen.shown?.id
        switch Int.random(in: 0 ..< 8, using: &random) {
        case 0: screen.clockTurn = screen.clockTurn == nil ? Int.random(in: 0 ..< 60, using: &random) : nil
        case 1 where screen.clockTurn != nil: screen.clockTurn = Int.random(in: 0 ..< 60, using: &random)
        case 2, 3:
          ids = newList()
          screen.list(ids)
        default: screen.clockTurn = screen.clockTurn.map { $0 == 0 ? 59 : $0 - 1 }
        }
        screen.pass(screen.clockTurn == nil ? 45 : 1)
        if screen.turns.number != number { last = ended }
        let isSlow = Int.random(in: 0 ..< 6, using: &random) == 0
        if isSlow { continue }
        screen.load()

        let place = "run \(run), step \(step), \(ids), clock \(screen.clockTurn ?? -1)"
        let others = Set(ids).subtracting(screen.broken).subtracting([last].compactMap(\.self))
        if !others.isEmpty, let last, screen.shown?.id == last { return XCTFail("\(last) again: \(place)") }
        if let turn = screen.clockTurn, others.contains(ids[turn % ids.count]), screen.shown?.id != ids[turn % ids.count] {
          return XCTFail("\(screen.shown?.id ?? "nothing") out of order: \(place)")
        }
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
    XCTAssertEqual(screen.tried, ["c", "b", "d"])
    XCTAssertEqual(screen.shown?.id, "d")

    screen.broken = ["a", "b", "c"]
    screen.clockTurn = 2
    screen.pass()
    screen.load()
    XCTAssertEqual(screen.tried, ["b", "c", "a"])
    XCTAssertEqual(screen.shown?.id, "d", "the one on screen left though no other could be loaded")
  }
}
