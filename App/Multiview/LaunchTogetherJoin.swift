import AdAstraCore

extension LaunchTogether {
  func added(_ new: [TileModel]) {
    guard isOn else { return }
    for tile in new { join(tile) }
    if run?.isMoving == false { run?.waitsFor.formUnion(new.map(\.id)) }
  }

  func joined(_ tile: TileModel) {
    guard isOn else { return }
    join(tile)
  }

  /// Loads the video under its still. During a start it then goes with the others; otherwise the group brings it to them.
  func join(_ tile: TileModel) {
    endJoin(tile.id)
    group.remove(tile.player)
    tile.fixedPoint = fixedPoint(of: tile)
    tile.holdStill()
    tile.awaitsPlace = true
    tile.player.pause()
    tile.loadFixed()
    let mine = serial
    let player = tile.player
    joins[tile.id] = [
      Task { [weak self] in
        await self?.waitUntilReady(player)
        guard let self, mine == serial, !Task.isCancelled, tile.player === player else { return }
        arrived(tile)
      },
      deadline(mine) { $0.expired(tile) },
    ]
  }

  func waitUntilReady(_ player: any PlayerControlling) async {
    let events = player.events()
    guard !player.isReady else { return }
    for await event in events where event == .ready { return }
  }

  private func deadline(_ mine: Int, then act: @escaping @MainActor (LaunchTogether) -> Void) -> Task<Void, Never> {
    Task { [weak self] in
      guard let time = self?.services.time else { return }
      do { try await time.sleep(for: Self.holdSeconds) } catch { return }
      guard let self, mine == serial else { return }
      act(self)
    }
  }

  private func endJoin(_ id: String) {
    for job in joins[id] ?? [] { job.cancel() }
    joins[id] = nil
  }

  private func arrived(_ tile: TileModel) {
    // A press while it loaded asks for another fixed point.
    guard tile.player.fixedPoint == tile.fixedPoint else { return join(tile) }
    endJoin(tile.id)
    if let run, !run.isMoving {
      // `go` counts in one that took over a reconnect only once it has started.
      if tile.phase == .reconnecting { tile.markStarted() }
      go()
      return sendAhead(tile)
    }
    let isFirst = !tiles.contains { $0 !== tile && group.contains($0.player) && !joining.contains($0.id) }
    // Under a move the others still show the place they are leaving.
    let clock = isFirst || run != nil ? knownClock : group.clock ?? knownClock
    let isPast = clock.map { group.isPast(tile.player, at: $0) } ?? false
    // A move places it, and its end takes the still off.
    if (run == nil && !isFirst) || isPast || tile.isLent { tile.isHeldByTogether = false }
    if isPast { return tile.endAtItsEnd() }
    tile.markStarted()
    checkIsDue = true
    hasPlayedForACheck = false
    if tile.isLent { return bringAlong(tile, to: clock) }
    group.add(tile.player)
    if isFirst {
      let zeros = [tile.player.clockZero].compactMap(\.self)
      for job in jobs { job.cancel() }
      // A play sent with the seek would undo it.
      return move(to: knownClock ?? TogetherRules.startClock(leadIns: zeros, mode: mode))
    }
    if run == nil, !viewerWantsPlay || tile.player.state == .playing { tile.liftHeldStill() }
  }

  /// A video that is not ready in time is left to its reconnect, and the others do not wait.
  private func expired(_ tile: TileModel) {
    leaveOut(tile)
    tile.handOver()
    go()
  }

  /// One that cannot play is not waited for.
  func gaveUp(_ tile: TileModel) {
    guard isOn else { return }
    leaveOut(tile)
    go()
  }

  private func leaveOut(_ tile: TileModel) {
    endJoin(tile.id)
    tile.isHeldByTogether = false
    group.remove(tile.player)
  }

  func removed(_ id: String) {
    guard isOn else { return }
    droppedJoins.remove(id)
    endJoin(id)
    keepWhoCanFollow()
    if tiles.count < 2 { return turnOff() }
    go()
  }
}
