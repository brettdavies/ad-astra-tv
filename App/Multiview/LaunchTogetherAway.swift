import AdAstraCore

extension LaunchTogether {
  /// Also the way back from the background.
  func resumeAfterInterruption() {
    guard isOn else { return }
    if let dropped = droppedRun {
      droppedRun = nil
      droppedJoins = []
      return begin(clock: dropped.target, plays: viewerWantsPlay)
    }
    for id in droppedJoins { tile(id).map(join) }
    droppedJoins = []
    if !multiview.isInBackground {
      let place = leftAt
      leftAt = nil
      // Under full screen the viewer's place stands, and leaving it brings the others.
      if let place, run == nil, !multiview.isFullScreen { return move(to: place) }
    }
    guard viewerWantsPlay, run == nil else { return }
    group.play()
    checkIsDue = true
  }

  /// A video lent to full screen sends the group nothing and follows nothing.
  func entered(_ tile: TileModel) {
    guard isOn else { return }
    run?.waitsFor.remove(tile.id)
    go()
    // A move still under way would otherwise bring this video back when it ends.
    if run?.isMoving == true {
      for job in jobs { job.cancel() }
      let target = run?.target
      finish()
      bringAlong(tile, to: target)
    }
    group.stepOut(tile.player)
    sendAhead(tile)
  }

  /// A video opened alone waits for no other: it goes to the place the start is heading for.
  func sendAhead(_ tile: TileModel) {
    guard let run, !run.isMoving, tile.isLent, tile.awaitsPlace, !joining.contains(tile.id),
          let place = run.target ?? knownClock, !group.isPast(tile.player, at: place)
    else { return }
    bringAlong(tile, to: place)
  }

  func returned(_ tile: TileModel) {
    guard isOn else { return }
    let player = tile.player
    // Read before stepping back, which moves the others and leaves whether they play alone.
    let wanted = player.wantsToPlay
    if multiview.isInBackground {
      viewerWantsPlay = tile.wasPlayingBeforeBackground
      // A plain video starts all again at its moment on the way back.
      if player.fixedPoint == nil, !tile.playback.isOver { droppedRun = Run(target: clock(of: tile)) }
      leftAt = clock(of: tile)
      return group.stepBack(player)
    }
    if tile.playback.isOver || run != nil || joining.contains(tile.id) {
      holdThroughWait(madeOn: tile, plays: wanted)
      waitWhereItStands(tile)
      group.stepBack(player)
      checkIsDue = true
      return
    }
    // Full screen can leave a player that loaded the plain video, which the group would match by its own dates.
    // Or one that never joined, as a video lent since before the start.
    if player.fixedPoint == nil || !group.contains(player) { return begin(clock: clock(of: tile), plays: wanted) }
    // Not there yet: all go to where the others are.
    if tile.awaitsPlace, let shared = sharedClock {
      group.stepBack(player)
      return move(to: shared)
    }
    viewerWantsPlay = wanted
    let place = clock(of: tile)
    // The others are stopped before they are brought, so that none plays on the way.
    if !wanted { group.pause(besides: player) }
    // One that the place is past would pull the others back to its end.
    if let place { endThosePast(place) }
    group.stepBack(player)
    if wanted {
      group.play(besides: player)
    } else if let place {
      // Coming back with a pause can leave them at another member's place.
      return move(to: place)
    }
    checkIsDue = true
    hasPlayedForACheck = false
  }

  /// One sent ahead of a start still waiting: the others go to where it is, and it waits with them.
  private func waitWhereItStands(_ tile: TileModel) {
    guard run?.isMoving == false, tile.isHeldByTogether, !tile.awaitsPlace, !tile.playback.isOver else { return }
    run?.target = clock(of: tile)
    knownClock = run?.target
    tile.player.pause()
    tile.holdStill()
    tile.awaitsPlace = true
  }

  /// A pause made on the video opened alone holds through a jump's wait.
  private func holdThroughWait(madeOn tile: TileModel, plays wanted: Bool) {
    guard run?.isMoving == false, !tile.awaitsPlace, !tile.playback.isOver, !joining.contains(tile.id) else { return }
    viewerWantsPlay = wanted
    if !wanted { group.pause(besides: tile.player) }
  }

  /// The videos are paused by the background; work under way is dropped and done again on the way back.
  func backgrounded() {
    guard isOn else { return }
    let place = run.map(\.target) ?? group.clock
    droppedRun = run?.isMoving == false ? run : nil
    droppedJoins.formUnion(joining)
    cancelWork()
    if droppedRun == nil { leftAt = place }
  }
}
