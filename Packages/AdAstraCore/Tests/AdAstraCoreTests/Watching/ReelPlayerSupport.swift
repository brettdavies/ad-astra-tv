@testable import AdAstraCore
import AdAstraTestSupport
import Foundation
import XCTest

@MainActor
final class ReelRig {
  static let liftoffPosition: Double = 1000
  static let edgePosition: Double = 1500

  let time = ManualTime()
  let isLive: Bool
  var active: any PlayerControlling
  private(set) var mover: FakePlayer
  let player: FakePlayer
  private(set) var started: [Int] = []
  private(set) var endings: [ReelPlayer.Ending] = []
  private(set) var holds: [Bool] = []
  private(set) var covers: [Bool] = []
  private(set) var flaky: FlakyPlayer?
  private(set) var reelPlayer: ReelPlayer?

  var reel: ReelPlayer {
    guard let reelPlayer else { preconditionFailure("the rig has no reel") }
    return reelPlayer
  }

  init(live: Bool = false, events: [LaunchEvent]? = nil) {
    isLive = live
    player = ReelRig.makePlayer(live: live)
    active = player
    mover = player
    let events = events ?? [
      Fixture.event("Hot-staging", at: 140, kind: .stageSeparation),
      Fixture.event("Booster Catch", at: 389, kind: .landCatch, confirmed: true, before: 30, after: 20),
    ]
    let file = Fixture.lifted(writtenAfter: 9000, events: events)
    let edge: Date? = live ? Fixture.liftoff.addingTimeInterval(Self.edgePosition - Self.liftoffPosition) : nil
    let moments = Moments.list(from: file, isLive: live, liveEdge: edge)
    reelPlayer = ReelPlayer(
      reel: ClipReel(moments: moments, liveEdge: edge), isLive: live, player: { [unowned self] in active },
      time: time, callbacks: callbacks()
    )
  }

  static func makePlayer(live: Bool) -> FakePlayer {
    let player = FakePlayer()
    player.dateOrigin = Fixture.liftoff.addingTimeInterval(-liftoffPosition)
    player.position = 500
    if live {
      player.seekableRange = 0 ... edgePosition
      player.duration = nil
    } else {
      player.duration = 86400
    }
    player.play()
    return player
  }

  func partDate(_ index: Int) -> Date { reel.reel.parts[index].start }

  func fail(parts: [Int]) {
    let flaky = FlakyPlayer(player, failing: Set(parts.map(partDate)))
    self.flaky = flaky
    active = flaky
  }

  func swap(to new: FakePlayer) {
    active = new
    mover = new
  }

  func begin() async {
    reel.start()
    await finish()
  }

  func finish() async {
    for _ in 0 ..< 400 where reel.isMoving {
      if time.pendingSleepers > 0 { await time.advance(by: ReelPlayer.fadeSeconds) } else { await Task.yield() }
    }
  }

  func play(_ seconds: Int) async {
    for _ in 0 ..< seconds {
      mover.advance(by: 1)
      reel.tick()
      await finish()
    }
  }

  private func callbacks() -> ReelPlayer.Callbacks {
    ReelPlayer.Callbacks(
      hold: { [unowned self] in holds.append($0) },
      cover: { [unowned self] in covers.append($0) },
      partStarted: { [unowned self] in started.append($0) },
      ended: { [unowned self] in endings.append($0) }
    )
  }
}

extension ReelRig {
  /// Starts the reel and holds its first date jump after the video has moved, so the jump is in flight.
  func holdTheFirstJump() async throws -> FlakyPlayer {
    fail(parts: [])
    let gate = try XCTUnwrap(flaky)
    gate.holdsDateSeeks = true
    reel.start()
    _ = await waitUntil { time.pendingSleepers == 1 }
    await time.advance(by: 0.31)
    _ = await waitUntil { gate.isHolding && time.pendingSleepers == 1 }
    XCTAssertEqual(holds, [true])
    XCTAssertEqual(covers, [true])
    return gate
  }
}
