import AdAstraCore

extension LaunchTogether {
  func resumeAfterInterruption() {
    guard isOn, viewerWantsPlay, run == nil, holding == nil else { return }
    resumeAfterPause(steady)
  }

  /// A picture lent to full screen leaves the hold it was part of; the rest go on without it.
  func entered(_ tile: TileModel) {
    guard isOn, holding != nil else { return }
    cancelWork()
    guard viewerWantsPlay else { return }
    tile.player.play()
    resumeAfterPause(members)
  }

  func returned(_ tile: TileModel) {
    guard isOn, !multiview.isInBackground else { return }
    if tile.playback.isOver {
      pendingCheck = true
      return
    }
    viewerWantsPlay = tile.player.wantsToPlay
    if viewerWantsPlay { pendingCheck = true } else { for other in active { other.player.pause() } }
  }

  /// The pictures are paused by the background; a start still being prepared is dropped and `resume` starts them again.
  func backgrounded() {
    guard isOn else { return }
    cancelWork()
  }
}
