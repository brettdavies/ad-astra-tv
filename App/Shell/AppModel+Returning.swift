import AdAstraCore
import Foundation

extension AppModel {
  func finishReturning() {
    returning = nil
    let state = services.catalog.state
    let now = services.time.now
    let gone = deadLink(in: state)
    defer { if let gone { report(gone) } }
    if pendingLink != nil {
      finishLink(in: state)
      return
    }
    if keepsScreenAfterReturn() { return }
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
    switch OpeningRules.opening(in: catalog, now: now) {
    case .gallery: leaveForGallery()
    case let opening: startLive(opening)
    }
  }

  private func finishLink(in state: CatalogState) {
    if let catalog = state.catalog {
      decide(catalog)
    } else {
      pendingLink = nil
      _ = resumeHeldMultiview()
    }
  }

  private func keepsScreenAfterReturn() -> Bool {
    if resumeHeldMultiview() {
      if case let .player(model, _) = screen, model.fromMultiview, model.video.isLive { jumpToLive(model) }
      return true
    }
    guard actedWhileReturning else { return false }
    multiview?.resume()
    if case let .player(model, _) = screen, model.video.isLive, !model.player.wantsToPlay { jumpToLive(model) }
    return true
  }

  private var splitCanPlay: Bool { multiview.map { !$0.session.allFinished } ?? false }

  /// The livestream on screen when the viewer left, unless that was longer ago than a player waits for a lost stream.
  private var endedWhileAway: Video? {
    guard case let .player(model, _) = screen, model.video.isLive, !model.isLent, let leftAt,
          services.time.now.timeIntervalSince(leftAt) <= Reconnector.giveUpAfter
    else { return nil }
    return model.video
  }

  private func leaveForGallery() {
    let ended = endedWhileAway
    defer { if let ended { show(.hasEnded(ended)) } }
    switch screen {
    case let .player(model, .multiview) where !model.video.isLive && multiview?.fullScreenID == model.video.id:
      multiview?.resume()
    case .player(_, .multiview) where splitCanPlay:
      returnToMultiview()
      multiview?.resume()
    case .multiview where splitCanPlay: multiview?.resume()
    case .player(_, .multiview), .multiview: leaveSplit()
    case let .player(model, origin) where model.video.isLive: goBack(to: origin, on: model.video.id)
    case .trouble: show(.gallery(focus: nil))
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
