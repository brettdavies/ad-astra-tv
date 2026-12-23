import AdAstraCore

extension LaunchTogether {
  func stalled(_ tile: TileModel) {
    guard isOn else { return }
    guard run == nil, holding == nil, joining.isEmpty, viewerWantsPlay, !multiview.isFullScreen, !tile.isLent else {
      pendingCheck = true
      return
    }
    cancelWork()
    let mine = serial
    holding = tile.id
    for member in active {
      member.isHeldByTogether = true
      member.player.pause()
    }
    jobs.append(Task { [weak self] in await self?.probe(tile, serial: mine) })
    jobs.append(deadline(mine) { $0.release(mine, handsOver: true) })
  }

  private func probe(_ tile: TileModel, serial mine: Int) async {
    let player = tile.player
    while mine == serial, !Task.isCancelled {
      if await player.preroll() { return release(mine, handsOver: false) }
      do { try await services.time.sleep(for: 1) } catch { return }
    }
  }

  private func release(_ mine: Int, handsOver: Bool) {
    guard mine == serial, let id = holding else { return }
    holding = nil
    for job in jobs { job.cancel() }
    jobs = []
    for member in tiles { member.isHeldByTogether = false }
    var members = active
    if handsOver, let tile = tile(id) {
      tile.handOver()
      members.removeAll { $0.id == id }
    }
    resumeAfterPause(members)
  }

  func added(_ new: [TileModel]) {
    guard isOn else { return }
    for tile in new { join(tile) }
  }

  func joined(_ tile: TileModel) {
    guard isOn else { return }
    join(tile)
  }

  private func join(_ tile: TileModel) {
    if run != nil || holding != nil { return begin(clock: leader(among: steady).flatMap(clock(of:))) }
    let mine = serial
    joining.insert(tile.id)
    tile.isHeldByTogether = true
    tile.player.pause()
    jobs.append(Task { [weak self] in await self?.runJoin(tile, serial: mine) })
    jobs.append(deadline(mine) { $0.joinExpired(tile, serial: mine) })
  }

  private func runJoin(_ tile: TileModel, serial mine: Int) async {
    await waitUntilReady(tile.player)
    guard mine == serial, !Task.isCancelled else { return }
    guard let now = leader(among: steady.filter { $0.id != tile.id }).flatMap(clock(of:)) else {
      return begin(clock: nil)
    }
    let place = await placeAfterJump(of: tile, at: now + (viewerWantsPlay ? Self.joinLeadSeconds : 0))
    guard mine == serial, !Task.isCancelled else { return }
    finishJoin(tile, place: place)
  }

  private func joinExpired(_ tile: TileModel, serial mine: Int) {
    guard mine == serial, joining.remove(tile.id) != nil else { return }
    tile.isHeldByTogether = false
    tile.handOver()
  }

  private func finishJoin(_ tile: TileModel, place: Double?) {
    guard joining.remove(tile.id) != nil else { return }
    tile.isHeldByTogether = false
    guard place != nil else { return tile.handOver() }
    pendingCheck = true
    guard viewerWantsPlay, let lead = leader(among: steady.filter { $0.id != tile.id }) else { return }
    let host = lead.player.hostTime
    let plan = StepKeeper.plan(readings(of: [lead, tile]), leader: lead.id, isPlaying: true, hostTime: host, aligns: true)
    if let start = plan.starts.first(where: { $0.id == tile.id }) {
      tile.player.start(at: start.at, hostTime: plan.hostTime)
    }
    keeper.started(at: host)
  }

  func removed(_ id: String) {
    joining.remove(id)
    if var current = run, current.pending.remove(id) != nil {
      current.placed[id] = nil
      run = current
      if current.pending.isEmpty { finish(current.serial) }
    }
    if holding == id { release(serial, handsOver: false) }
    if tiles.count < 2 { turnOff() }
  }
}
