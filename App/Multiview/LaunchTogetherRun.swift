import AdAstraCore

extension LaunchTogether {
  func cancelWork() {
    serial += 1
    sentTo = nil
    leftAt = nil
    for job in jobs { job.cancel() }
    jobs = []
    // Only the stills this work put up come down; a video that cannot play keeps its own.
    for tile in tiles where tile.isHeldByTogether && tile.phase != .cannotPlay {
      tile.liftHeldStill()
    }
    run = nil
    for job in joins.values.joined() { job.cancel() }
    joins = [:]
    for tile in tiles { tile.isHeldByTogether = false }
  }

  /// One path for a mode's start, a switch and a new start: a new group, every video loaded, then one moved and played.
  func begin(clock requested: Double?, plays: Bool = true) {
    let joiners = joining
    cancelWork()
    group.removeAll()
    group = PlayGroup()
    viewerWantsPlay = plays
    checkIsDue = false
    for tile in tiles { tile.fixedPoint = fixedPoint(of: tile) }
    let taking = tiles.filter {
      !$0.isLent && $0.phase != .cannotPlay && ($0.phase != .reconnecting || joiners.contains($0.id))
        && zero(of: $0) != nil
    }
    // Where a start goes by itself is only known once loaded; until then the readout shows the mode's usual lead.
    knownClock = requested ?? TogetherRules.startClock(leadIns: [], mode: mode)
    for tile in taking {
      if tile.playback.isOver {
        if let requested, group.isPast(tile.player, at: requested) { continue }
        revive(tile)
      }
      join(tile)
    }
    // Set once every join is registered, so that none of them starts the group on its own.
    if !joins.isEmpty { run = Run(target: requested, waitsFor: joining) }
    // At a start they join before they are ready, so that they follow the one move. At any other time the others
    // would wait for a video that still loads.
    for tile in taking where joins[tile.id] != nil && !tile.isLent { group.add(tile.player) }
  }

  /// Liftoff, Landing and Next Moment are one seek of the group.
  func jump(to requested: Double?, event new: Double) {
    guard isOn else { return }
    event = new
    hasStartedAgain = false
    viewerWantsPlay = true
    for tile in tiles { tile.fixedPoint = fixedPoint(of: tile) }
    // One still loading for an earlier press loads for this one, before anything is read from it.
    for tile in tiles where joining.contains(tile.id) && tile.player.fixedPoint != tile.fixedPoint { join(tile) }
    // A start that still loads goes to the new place.
    if let current = run, !current.isMoving {
      let reloads = active.filter { !joining.contains($0.id) && showsAnotherMoment($0) }
      let awaited = withData(reloads)
      for tile in reloads { join(tile) }
      return wait(for: current.waitsFor.union(awaited), target: requested)
    }
    for job in jobs { job.cancel() }
    keepWhoCanFollow()
    let reloads = active.filter { group.contains($0.player) && showsAnotherMoment($0) }
    let awaited = withData(reloads)
    for tile in reloads { join(tile) }
    let target = requested
      ?? TogetherRules.startClock(leadIns: active.compactMap(\.player.clockZero), mode: mode)
    // A group moved before they have loaded would play on without them, or with none would not move at all.
    if awaited.isEmpty { move(to: target) } else { wait(for: awaited, target: requested) }
    let ended = tiles.filter { $0.playback.isOver && !$0.isLent && zero(of: $0) != nil }
    for tile in ended where !group.isPast(tile.player, at: target) {
      revive(tile)
      join(tile)
    }
  }

  /// The system suspends a video that is out of data, and no jump waits for one. Read before it leaves to load.
  private func withData(_ videos: [TileModel]) -> Set<String> {
    Set(videos.filter { !$0.player.isSuspended }.map(\.id))
  }

  private func wait(for ids: Set<String>, target: Double?) {
    run = Run(target: target, waitsFor: ids)
    knownClock = target ?? TogetherRules.startClock(leadIns: [], mode: mode)
  }

  /// A recording whose own clock jumps between its fixed point and the event shows another moment there.
  private func showsAnotherMoment(_ tile: TileModel) -> Bool {
    let player = tile.player
    guard player.fixedPoint != tile.fixedPoint, let zero = zero(of: tile),
          let place = player.clockZero.map({ $0 + event }), let shown = player.date(at: place)
    else { return false }
    return abs(shown.timeIntervalSince(zero) - event) > Self.jumpSeconds
  }

  /// Once nothing it waits for still loads: all join, one is moved, and one plays when all stand there.
  func go() {
    guard let current = run, !current.isMoving, current.waitsFor.isDisjoint(with: joining) else { return }
    let ready = active.filter(\.player.isReady)
    for tile in ready { group.add(tile.player) }
    move(to: current.target ?? TogetherRules.startClock(leadIns: ready.compactMap(\.player.clockZero), mode: mode))
  }

  func move(to target: Double) {
    run = Run(target: target, isMoving: true)
    knownClock = target
    endThosePast(target)
    let mine = serial
    group.seek(to: target)
    jobs = [Task { [weak self] in
      guard let self else { return }
      await group.arrive(at: target, time: services.time)
      if mine == serial, !Task.isCancelled { finish() }
    }]
  }

  func finish() {
    let target = run?.target
    run = nil
    jobs = []
    for tile in tiles where !tile.playback.isOver && !joining.contains(tile.id) {
      let wasAwaited = tile.awaitsPlace
      tile.isHeldByTogether = false
      // Its end was not heeded while it was lined up, and is not reported again.
      if wasAwaited, group.isPast(tile.player, at: clock(of: tile) ?? 0) {
        tile.endAtItsEnd()
        continue
      }
      guard tile.isLent || group.contains(tile.player) else { continue }
      if tile.phase == .reconnecting { tile.markStarted() }
      if !viewerWantsPlay || tile.player.state == .playing { tile.liftHeldStill() }
      // One opened alone since it was placed keeps the viewer's place.
      if tile.isLent, wasAwaited { bringAlong(tile, to: target) }
    }
    if viewerWantsPlay { group.play() } else { group.pause() }
    sentTo = target.map { ($0, services.time.now) }
    checkIsDue = true
    hasPlayedForACheck = false
    refreshReadout()
  }

  /// A lent video follows nothing, so the app moves it, and plays it once it is there.
  /// Until then it awaits its place: its pause and its place are not the viewer's.
  func bringAlong(_ tile: TileModel, to clock: Double?) {
    let player = tile.player
    guard let clock, let zero = player.clockZero else { return }
    tile.awaitsPlace = true
    tile.lentMoves += 1
    let move = tile.lentMoves
    Task { [weak self] in
      _ = await player.seek(to: max(0, zero + clock), tolerance: 0)
      // Dropped work leaves no place to await.
      guard let self, move == tile.lentMoves, tile.awaitsPlace, tile.isLent, tile.player === player else { return }
      tile.awaitsPlace = false
      if viewerWantsPlay { player.play() }
    }
  }

  func endThosePast(_ clock: Double) {
    let past = group.leaving(beforeJumpTo: clock)
    for tile in tiles where past.contains(where: { $0 === tile.player }) { tile.endAtItsEnd() }
  }

  private func revive(_ tile: TileModel) {
    tile.revive()
    multiview.session.reopen(tile.id)
    multiview.applyToAll()
  }

  /// Moves one picture to where the mode would start it, without turning the mode on.
  func placeAlone(_ tile: TileModel, mode wanted: TogetherMode) async -> Bool {
    mode = wanted
    event = 0
    tile.fixedPoint = fixedPoint(of: tile)
    tile.loadFixed()
    let player = tile.player
    await waitUntilReady(player)
    guard !Task.isCancelled, tile.player === player, let zero = player.clockZero else { return false }
    let place = zero + TogetherRules.startClock(leadIns: [zero], mode: wanted)
    let moved = await player.seek(to: place, tolerance: 0)
    return moved && !Task.isCancelled
  }
}
