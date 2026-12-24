import AdAstraCore
import Foundation

extension LaunchTogether {
  /// Where a picture's own launch-clock zero sits in its stream, valid for the same date and the same player.
  struct Zero {
    let date: Date
    let position: Double
    weak var player: (any PlayerControlling)?
  }

  static let zeroAim: Double = 0.01
  static let zeroReach: Double = 0.25

  func zeroPosition(of tile: TileModel) -> Double? {
    guard let kept = zeros[tile.id], kept.date == liftoff(of: tile), kept.player === tile.player else { return nil }
    return kept.position
  }

  /// Hides the picture while its zero is mapped, so the frame at liftoff is never seen; a kept zero needs no cover.
  func coverWhileMapping(_ tile: TileModel) -> () -> Void {
    guard zeroPosition(of: tile) == nil else { return {} }
    tile.cover(true)
    return { [weak tile] in tile?.cover(false) }
  }

  /// Jumps the picture to its zero once, and keeps where the zero is as a position, which stamps that wobble can't move.
  func mappedZero(of tile: TileModel) async -> Double? {
    if let kept = zeroPosition(of: tile) { return kept }
    guard let zero = liftoff(of: tile) else { return nil }
    let player = tile.player
    guard await DateSeeker(player: player).jump(to: zero, within: Self.zeroAim), !Task.isCancelled,
          tile.player === player, let landed = player.currentDate
    else { return nil }
    let place = player.position + zero.timeIntervalSince(landed)
    zeros[tile.id] = Zero(date: zero, position: place, player: player)
    return place
  }

  func dateClock(of tile: TileModel) -> Double? {
    guard let liftoff = liftoff(of: tile), let date = tile.player.currentDate else { return nil }
    return TogetherRules.clock(of: date, liftoff: liftoff)
  }

  func positionClock(of tile: TileModel, at position: Double) -> Double? {
    zeroPosition(of: tile).map { position - $0 }
  }

  /// The position's clock, unless the stamps say the picture is more than a quarter second elsewhere: a gap in between.
  func clock(of tile: TileModel, at position: Double) -> Double? {
    guard let byDate = dateClock(of: tile) else { return nil }
    guard let byPosition = positionClock(of: tile, at: position), abs(byPosition - byDate) <= Self.zeroReach else {
      return byDate
    }
    return byPosition
  }

  func clock(of tile: TileModel) -> Double? { clock(of: tile, at: tile.player.position) }

  /// The place to start at once the picture has been moved to launch clock `target`, or nil when it cannot be.
  func placeAfterJump(of tile: TileModel, at target: Double) async -> Double? {
    guard let liftoff = liftoff(of: tile) else { return nil }
    let lift = coverWhileMapping(tile)
    defer { lift() }
    let player = tile.player
    let date = liftoff.addingTimeInterval(target)
    var place = await placeFromZero(of: tile, player: player, at: target, date: date)
    if place == nil, !Task.isCancelled, tile.player === player { place = await placeByDate(player, date) }
    guard let place, !Task.isCancelled, tile.player === player else { return nil }
    var prerolled = await player.preroll()
    if !prerolled, !Task.isCancelled { prerolled = await player.preroll() }
    return prerolled ? place : nil
  }

  private func placeFromZero(
    of tile: TileModel, player: any PlayerControlling, at target: Double, date: Date
  ) async -> Double? {
    guard let zero = await mappedZero(of: tile) else { return nil }
    let place = max(0, zero + target)
    _ = await player.seek(to: place, tolerance: 0)
    guard !Task.isCancelled, let landed = player.currentDate, abs(landed.timeIntervalSince(date)) <= Self.zeroReach
    else { return nil }
    return place
  }

  private func placeByDate(_ player: any PlayerControlling, _ date: Date) async -> Double? {
    let seeker = DateSeeker(player: player)
    var jumped = await seeker.jump(to: date, within: Self.zeroAim)
    if !jumped, !Task.isCancelled { jumped = await seeker.jump(to: date) }
    guard jumped, let landed = player.currentDate else { return nil }
    return TogetherRules.startPlace(position: player.position, date: landed, target: date)
  }

  func logCheck(_ group: [TileModel], readings: [StepReading], leader: String) {
    let lead = readings.first { $0.id == leader }?.clock
    func ms(_ seconds: Double?) -> String { seconds.map { String(format: "%.0f", $0 * 1000) } ?? "-" }
    let parts = zip(group, readings).map { tile, reading in
      let miss = lead.flatMap { lead in reading.clock.map { $0 - lead } }
      let byPosition = positionClock(of: tile, at: reading.position)
      return "\(tile.id) miss \(ms(miss)) ms, clock date \(ms(dateClock(of: tile))) position \(ms(byPosition)) ms"
    }
    DebugLog.write("check " + parts.joined(separator: "; "))
  }
}
