import AdAstraCore

extension MultiviewModel {
  func perform(_ button: ControlButton) {
    viewerActed()
    guard let tile = soundID.flatMap(tile) else { return }
    switch button {
    case .two: keepTwo()
    case .upToFour: widen()
    case .makeLarge:
      session.makeLarge(tile.id)
      changed(focus: modeFocus)
    case .remove: remove(tile)
    case .launchTogether, .landTogether, .liftoff, .landing, .nextMoment: performTogether(button)
    case .tryAgain, .watchLive, .watchFromStart, .playFromStart: performOnPicture(button, tile)
    }
  }

  private func performOnPicture(_ button: ControlButton, _ tile: TileModel) {
    switch button {
    case .tryAgain:
      session.reopen(tile.id)
      tile.retry()
      applyToAll()
    case .watchLive: tile.watchLive()
    case .watchFromStart: tile.watchFromStart()
    case .playFromStart: if tile.phase == .ended { restart(tile) } else { tile.playFromStart() }
    default: return
    }
    acted()
  }

  func add(_ video: Video) {
    viewerActed()
    guard session.add(video) != .none else { return }
    asksToAdd = false
    syncTiles()
    refreshControls()
    requestFocus(tiles.count < TileLayout.maxPictures ? firstControlFocus() : modeFocus)
  }

  func syncTiles() {
    let wanted = session.videos
    let dropped = tiles.filter { tile in !wanted.contains { $0.id == tile.id } }
    for tile in dropped { tile.close() }
    var created: [TileModel] = []
    tiles = wanted.map { video in
      if let existing = tile(video.id) { return existing }
      let new = makeTile(video)
      created.append(new)
      return new
    }
    applyToAll()
    for tile in created { tile.start(plays: !together.isOn) }
    for tile in dropped { together.removed(tile.id) }
    together.added(created)
    refreshControls()
  }

  private func keepTwo() {
    session.keepTwo()
    services.preferences.multiviewMode = .two
    asksToAdd = false
    changed(focus: .button(.two))
  }

  private func widen() {
    let added = session.widen(using: catalogVideos())
    services.preferences.multiviewMode = .upToFour
    asksToAdd = false
    syncTiles()
    refreshControls()
    if added.isEmpty, tiles.count < TileLayout.maxPictures, !controls.row.isEmpty {
      asksToAdd = true
      refreshControls()
      requestFocus(firstControlFocus())
      announce(TileWords.addAVideo)
    } else {
      requestFocus(.button(.upToFour))
    }
  }

  private func remove(_ tile: TileModel) {
    session.remove(tile.id)
    asksToAdd = false
    syncTiles()
    refreshControls()
    requestFocus(tiles.count > 1 ? modeFocus : firstControlFocus())
  }

  private func restart(_ tile: TileModel) {
    guard let at = tiles.firstIndex(where: { $0 === tile }) else { return }
    let newest = services.catalog.state.catalog?.videos.first { $0.id == tile.id } ?? tile.video
    tile.close()
    session.replace(tile.id, with: newest)
    let fresh = makeTile(newest)
    tiles[at] = fresh
    applyToAll()
    fresh.start(startsOver: true)
  }

  private func changed(focus target: MultiviewFocus?) {
    syncTiles()
    refreshControls()
    requestFocus(target)
  }

  func acted() {
    refreshControls()
    if tiles.count > 1 { closeControls() } else { requestFocus(firstControlFocus()) }
  }
}
