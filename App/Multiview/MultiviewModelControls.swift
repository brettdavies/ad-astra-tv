import AdAstraCore

extension MultiviewModel {
  enum OpenFocus { case first, afterPress }

  struct PlayerReturn {
    let video: Video
    let origin: Origin
    let startAt: Double?
  }

  func openAtStart() {
    if tiles.count < 2 { openControls(.first) } else { requestFocus(soundID.map(MultiviewFocus.tile)) }
  }

  func openControls(_ how: OpenFocus) {
    guard !isClosed, !isFullScreen, !controls.isOpen else { return }
    closedByTimerAt = nil
    controlsLead = liveLine?.videoID
    liveLine = nil
    lineTimer?.cancel()
    asksToAdd = false
    controls.isOpen = true
    refreshControls()
    noteActivity()
    switch how {
    case .first: requestFocus(firstControlFocus())
    case .afterPress:
      requestFocus(pressFocus())
      if let title = soundID.flatMap(tile)?.video.title { announce(TileWords.controlsFor(title)) }
    }
  }

  func closeControls() {
    guard controls.isOpen, tiles.count > 1 else { return }
    controls.isOpen = false
    closedByTimerAt = nil
    controlsLead = nil
    asksToAdd = false
    refreshControls()
    noteActivity()
    if focus?.isInControls ?? true { requestFocus(soundID.map(MultiviewFocus.tile)) }
  }

  func closeControlsByTimer() {
    guard controls.isOpen, tiles.count > 1 else { return }
    closeControls()
    closedByTimerAt = services.time.now
  }

  private var selectIsLate: Bool {
    closedByTimerAt.map { services.time.now.timeIntervalSince($0) < ControlRules.lateSelectSeconds } ?? false
  }

  func closeControlsOnBack() -> Bool {
    guard controls.isOpen, tiles.count > 1 else { return false }
    closeControls()
    return true
  }

  func returnToPlayer() -> PlayerReturn? {
    guard tiles.count == 1, cameFromPlayer, let tile = tiles.first else { return nil }
    let place = tile.video.isLive ? nil : tile.player.position
    return PlayerReturn(video: tile.video, origin: openedFrom, startAt: place.flatMap { $0 > 0 ? $0 : nil })
  }

  func pressed(_ id: String) -> Bool {
    viewerActed()
    guard let tile = tile(id), !selectIsLate else { return false }
    if session.hear(id) { applyToAll() }
    let opensFullScreen = tile.phase == .opening || tile.phase == .playing
    if controls.isOpen {
      if tiles.count == 1, opensFullScreen { return true }
      refreshControls()
      announce(TileWords.controlsFor(tile.video.title))
      requestFocus(pressFocus())
      return false
    }
    if opensFullScreen { return true }
    openControls(.afterPress)
    return false
  }

  func showControls(for id: String) {
    guard tile(id) != nil, !isFullScreen else { return }
    if session.hear(id) { applyToAll() }
    openControls(.first)
  }

  func opensControlsOnDown(_ id: String) -> Bool {
    guard !controls.isOpen, !isFullScreen, let index = session.index(of: id) else { return false }
    return TileLayout.isBottom(index, ofPictures: tiles.count)
  }

  func downPressed(on id: String) {
    guard opensControlsOnDown(id) else { return }
    openControls(.first)
  }

  func moved(to id: String) {
    guard !isFullScreen else { return }
    noteActivity()
    guard session.hear(id) else { return }
    applyToAll()
    refreshControls()
  }

  func focusMoved(to new: MultiviewFocus?) {
    let old = focus
    let wasArmed = isArmed
    focus = new
    guard let new else { return }
    if wasArmed { viewerActed() }
    guard case let .tile(id) = new else {
      isArmed = true
      return
    }
    if !wasArmed {
      if id == soundID { isArmed = true } else { requestFocus(initialFocus) }
    } else if old?.isInControls == true, !stillThere(old), id != soundID {
      requestFocus(.tile(soundID ?? id))
    } else {
      moved(to: id)
    }
  }

  private func stillThere(_ focus: MultiviewFocus?) -> Bool {
    guard controls.isOpen else { return false }
    switch focus {
    case let .row(id)?: return controls.row.contains { $0.id == id }
    case let .button(button)?: return controls.buttons.contains(button)
    default: return false
    }
  }

  func requestFocus(_ target: MultiviewFocus?) {
    guard let target else { return }
    focusSerial += 1
    focusRequest = FocusRequest(target: target, serial: focusSerial)
  }

  func refreshControls() {
    var next = ControlsState(isOpen: controls.isOpen)
    if let tile = soundID.flatMap(tile), let index = session.index(of: tile.id) {
      let picture = tile.soundPicture(canPlayFromStart: canPlayFromStart(tile))
      let replaces = ControlRules.replaces(picture, ofPictures: tiles.count)
      next.subjectID = tile.id
      next.title = tile.video.title
      next.buttons = ControlRules.buttons(for: picture, at: index, of: tiles.count, together: together.controls, canLand: together.canLand)
      next.selected = ControlRules.selectedMode(ofPictures: tiles.count)
      next.selectedButton = ControlRules.selectedButton(ofPictures: tiles.count, together: together.isOn ? together.mode : nil)
      next.replaces = replaces
      next.heading = ControlRules.heading(
        replacing: replaces ? tile.video.shortTitle ?? tile.video.title : nil, asksToAdd: asksToAdd
      )
      if controls.isOpen { next.row = rowVideos() }
    }
    if !next.isOpen { together.releaseRowFiles() }
    if next != controls { controls = next }
  }

  var initialFocus: MultiviewFocus? {
    controls.isOpen ? firstControlFocus() : soundID.map(MultiviewFocus.tile)
  }

  func firstControlFocus() -> MultiviewFocus? {
    resolve(ControlRules.firstFocus(rowIsEmpty: controls.row.isEmpty, buttons: controls.buttons))
  }

  func pressFocus() -> MultiviewFocus? {
    let target = ControlRules.targetAfterPress(on: controls.buttons)
    if target == .row, controls.row.isEmpty { return firstControlFocus() }
    return resolve(target)
  }

  var modeFocus: MultiviewFocus? {
    controls.selectedButton.map(MultiviewFocus.button) ?? firstControlFocus()
  }

  func catalogVideos() -> [Video] {
    guard let catalog = services.catalog.state.catalog else { return [] }
    return VideoList.videos(in: catalog, filters: VideoFilters(), now: services.time.now)
  }

  private func resolve(_ target: ControlTarget?) -> MultiviewFocus? {
    switch target {
    case let .button(button)?: .button(button)
    case .row?: controls.row.first.map { .row($0.id) }
    case nil: nil
    }
  }

  private func canPlayFromStart(_ tile: TileModel) -> Bool {
    guard tile.video.isLive else { return true }
    guard let newest = services.catalog.state.catalog?.videos.first(where: { $0.id == tile.id }) else { return false }
    return newest.state == .ended && newest.streamURL != nil
  }
}
