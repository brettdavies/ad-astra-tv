import AdAstraCore

/// Stays first in the row until something else is added or the controls close, so one Select brings it back.
struct RemovedPicture {
  let id: String
  /// The mode its leaving ended, which its return turns on again.
  var endedMode: TogetherMode?
}

extension MultiviewModel {
  func perform(_ button: ControlButton) {
    viewerActed()
    guard !selectIsHeld, let tile = subject else { return }
    holdSelect(for: ControlRules.secondSelectSeconds)
    removed?.endedMode = nil
    switch button {
    case .makeLarge:
      session.makeLarge(tile.id)
      syncTiles()
      requestFocus(.tile(soundID ?? tile.id))
    case .remove:
      let endsMode = together.isOn && tiles.count <= TogetherChoices.minimum
      removed = RemovedPicture(id: tile.id, endedMode: endsMode ? together.mode : nil)
      session.remove(tile.id)
      changed()
    case .watchBroadcast:
      guard let broadcast else { return }
      closeControls()
      onWatch(broadcast)
    case .nextMoment: stepToNextMoment()
    case .launchTogether, .landTogether, .liftoff, .landing: performTogether(button)
    case .tryAgain, .watchLive, .watchFromStart, .playFromStart: performOnPicture(button, tile)
    }
  }

  private func performOnPicture(_ button: ControlButton, _ tile: TileModel) {
    session.hear(tile.id)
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
    guard !selectIsHeld else { return }
    if asksWhatToReplace { return chooseReplaced(for: video) }
    let over = subject.flatMap { $0.playback.isOver ? $0.id : nil }
    guard session.add(video, replacing: over) != .none else { return }
    holdSelect(for: ControlRules.secondSelectSeconds)
    let mode = removed?.id == video.id ? removed?.endedMode : nil
    removed = nil
    changed()
    if let mode, tiles.count >= TogetherChoices.minimum { turnOnTogetherWhenReady(mode: mode, resumes: true) }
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

  func changed() {
    syncTiles()
    requestFocus(firstControlFocus())
  }

  func acted() {
    refreshControls()
    if tiles.count > 1 { closeControls() } else { requestFocus(firstControlFocus()) }
  }
}
