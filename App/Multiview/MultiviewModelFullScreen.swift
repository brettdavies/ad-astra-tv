import AdAstraCore

extension MultiviewModel: PlayerLender {
  func enterFullScreen(_ id: String) -> TileModel? {
    guard !isFullScreen, let tile = tile(id), tile.phase.canGoFullScreen else { return nil }
    session.hear(id)
    fullScreenID = id
    for hidden in tiles { hidden.setAttached(false) }
    tile.lend()
    if tile.wasPlayingBeforeBackground {
      tile.wasPlayingBeforeBackground = false
      tile.player.play()
    }
    tile.configure(hasSound: true, maximumHeight: nil, buffer: 0)
    together.entered(tile)
    applyToAll()
    noteActivity()
    DebugLog.write("multiview full screen \(id)")
    return tile
  }

  func exitFullScreen() {
    guard let id = fullScreenID, let tile = tile(id) else { return }
    // The stack first gives focus back to the picture that had it, and the sound may belong to another.
    isArmed = false
    fullScreenID = nil
    for shown in tiles { shown.setAttached(true) }
    tile.takeBack()
    if isInBackground { tile.wasPlayingBeforeBackground = tile.wasPlayingBeforeBackground || tile.player.wantsToPlay }
    applyToAll()
    together.returned(tile)
    requestFocus(.tile(soundID ?? id))
    noteActivity()
    DebugLog.write("multiview back from full screen \(id)")
  }

  func playerSwapped(from old: any PlayerControlling, to new: any PlayerControlling) {
    guard let tile = tiles.first(where: { $0.player === old }) else {
      new.close()
      return
    }
    tile.adopt(new)
  }

  /// A picture in full screen goes back to the split as it was; a split under a player is paused as the background
  /// pauses it and picks up where it was.
  func keepUnderPlayer() {
    guard !isUnderPlayer, !isClosed else { return }
    releaseHold()
    isUnderPlayer = true
    for hidden in tiles { hidden.setAttached(false) }
    scenePhaseChanged(.background)
  }

  /// With the app in the background the pictures stay paused, and `resume` starts them once it is back.
  func comeBack(resumes: Bool) {
    guard isUnderPlayer else { return }
    isUnderPlayer = false
    isArmed = false
    for shown in tiles { shown.setAttached(true) }
    if session.allFinished { return onAllEnded() }
    if resumes { resume() }
    requestFocus(soundID.map(MultiviewFocus.tile))
  }

  /// A live broadcast joins the pictures with the sound and the focus.
  func join(_ video: Video) {
    viewerActed()
    guard session.add(video) != .none else { return }
    _ = session.hear(video.id)
    syncTiles()
    requestFocus(.tile(video.id))
  }
}
