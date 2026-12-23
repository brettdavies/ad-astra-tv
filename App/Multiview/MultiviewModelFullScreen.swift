import AdAstraCore

extension MultiviewModel: PlayerLender {
  func enterFullScreen(_ id: String) -> TileModel? {
    guard !isFullScreen, let tile = tile(id), tile.phase == .opening || tile.phase == .playing else { return nil }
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
    fullScreenID = nil
    for shown in tiles { shown.setAttached(true) }
    tile.takeBack()
    if isInBackground { tile.wasPlayingBeforeBackground = true }
    applyToAll()
    together.returned(tile)
    requestFocus(.tile(id))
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
}
