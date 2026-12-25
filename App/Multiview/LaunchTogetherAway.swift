import AdAstraCore

extension LaunchTogether {
  func resumeAfterInterruption() {
    guard isOn else { return }
    rejoin(droppedJoins)
    droppedJoins = []
    guard viewerWantsPlay, run == nil, holding == nil else { return }
    resumeAfterPause(steady)
  }

  /// A picture lent to full screen leaves the hold it was part of; the rest go on without it.
  func entered(_ tile: TileModel) {
    guard isOn, holding != nil else { return }
    let waiting = joining.subtracting([tile.id])
    cancelWork()
    rejoin(waiting)
    guard viewerWantsPlay else { return }
    tile.player.play()
    resumeAfterPause(members)
  }

  func returned(_ tile: TileModel) {
    guard isOn else { return }
    if multiview.isInBackground {
      viewerWantsPlay = tile.wasPlayingBeforeBackground
      return
    }
    if tile.playback.isOver || run != nil || joining.contains(tile.id) {
      pendingCheck = true
      return
    }
    viewerWantsPlay = tile.player.wantsToPlay
    if viewerWantsPlay { pendingCheck = true } else { for other in active { other.player.pause() } }
  }

  /// The pictures are paused by the background; work being prepared is dropped and `resume` starts the pictures again.
  func backgrounded() {
    guard isOn else { return }
    droppedJoins.formUnion(joining)
    cancelWork()
  }

  private func rejoin(_ ids: Set<String>) {
    for id in ids { tile(id).map(join) }
  }
}
