import AdAstraCore

extension AppModel {
  func finishReturning() {
    returning = nil
    let state = services.catalog.state
    let now = services.time.now
    if pendingLink != nil {
      if let catalog = state.catalog { decide(catalog) } else { pendingLink = nil }
      return
    }
    if actedWhileReturning { return }
    var liveOnScreen: PlayerModel?
    if case let .player(model, _) = screen, model.video.isLive { liveOnScreen = model }
    guard case let .ready(catalog, _) = state else {
      if let liveOnScreen { jumpToLive(liveOnScreen) }
      return
    }
    if let liveOnScreen, OpeningRules.isLive(liveOnScreen.video.id, in: catalog, now: now) {
      jumpToLive(liveOnScreen)
      return
    }
    switch OpeningRules.opening(in: catalog, now: now, remembered: services.preferences.multiviewMode) {
    case .gallery: leaveForGallery()
    case let opening: perform(.rules(opening))
    }
  }

  private func leaveForGallery() {
    switch screen {
    case let .player(model, _): show(.gallery(focus: .video(model.video.id)))
    case .multiview: show(.gallery(focus: nil))
    default: break
    }
  }

  private func jumpToLive(_ model: PlayerModel) {
    let player = model.player
    player.play()
    Task {
      if let end = player.seekableRange?.upperBound { _ = await player.seek(to: end, tolerance: 0) }
    }
  }
}
