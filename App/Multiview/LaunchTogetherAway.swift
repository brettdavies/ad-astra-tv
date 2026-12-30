import AdAstraCore

extension LaunchTogether {
  func resumeAfterInterruption() {
    guard isOn else { return }
    if let dropped = droppedRun {
      droppedRun = nil
      droppedJoins = []
      return begin(clock: dropped.target, plays: viewerWantsPlay)
    }
    for id in droppedJoins { tile(id).map(join) }
    droppedJoins = []
    guard viewerWantsPlay, run == nil else { return }
    group.play()
    checkIsDue = true
  }

  /// A video lent to full screen sends the group nothing and follows nothing.
  func entered(_ tile: TileModel) {
    guard isOn else { return }
    group.stepOut(tile.player)
  }

  func returned(_ tile: TileModel) {
    guard isOn else { return }
    let player = tile.player
    // Read before stepping back, which moves the others and leaves whether they play alone.
    let wanted = player.wantsToPlay
    if multiview.isInBackground {
      viewerWantsPlay = tile.wasPlayingBeforeBackground
      return group.stepBack(player)
    }
    if tile.playback.isOver || run != nil || joining.contains(tile.id) {
      group.stepBack(player)
      checkIsDue = true
      return
    }
    // Full screen can leave a player that loaded the plain video, which the group would match by its own dates.
    if player.fixedPoint == nil { return begin(clock: clock(of: tile), plays: wanted) }
    viewerWantsPlay = wanted
    guard group.contains(player) else {
      if !wanted { group.pause() }
      return join(tile)
    }
    group.stepBack(player)
    if wanted { player.play() } else { player.pause() }
    checkIsDue = true
    hasPlayedForACheck = false
  }

  /// The videos are paused by the background; work under way is dropped and done again on the way back.
  func backgrounded() {
    guard isOn else { return }
    droppedRun = run?.isMoving == false ? run : nil
    droppedJoins.formUnion(joining)
    cancelWork()
  }
}
