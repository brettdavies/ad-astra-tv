import AdAstraCore
import SwiftUI

extension AppModel {
  func showMultiview(_ start: MultiviewStart, showsStill: Bool) {
    let live = services.catalog.state.catalog.map { OpeningRules.liveVideos(in: $0, now: services.time.now) } ?? []
    let mode = services.preferences.multiviewMode
    let session =
      switch start {
      case let .live(id): MultiviewSession(live: live, soundOn: id, mode: mode)
      case let .with(video): MultiviewSession(live: live, first: video, mode: mode)
      case let .together(videos): chosenSession(videos)
      }
    present(session, as: start)
  }

  /// Opens the two videos, and Launch Together on them as soon as both can start together.
  func showTogether(_ first: Video, _ second: Video) {
    releaseTogether()
    together = TogetherModel(choosing: [first.id, second.id])
    together?.hasStarted = true
    present(chosenSession([first, second]), as: .with(first), linked: true)
    multiview?.turnOnTogetherWhenReady()
  }

  func returnToVideo(_ back: MultiviewModel.PlayerReturn) {
    viewerActed = true
    if returning != nil { actedWhileReturning = true }
    open(
      back.video, options: WatchOptions(showsOffer: false, startAt: back.startAt), origin: back.origin,
      showsStill: false
    )
  }

  /// The chosen videos and no live one, the first with the sound.
  private func chosenSession(_ videos: [Video]) -> MultiviewSession {
    var session = MultiviewSession(live: [], first: videos[0], mode: services.preferences.multiviewMode)
    for video in videos.dropFirst() { session.add(video) }
    return session
  }

  private func present(_ session: MultiviewSession, as start: MultiviewStart, linked: Bool = false) {
    let openedFrom = playerOrigin
    retirePlayer()
    closeMultiview()
    guard !session.videos.isEmpty else { return show(.gallery(focus: nil)) }
    let model = MultiviewModel(services: services, session: session) { [weak self] in
      guard let self else { return }
      show(splitCameFromTogetherPage ? .launchTogether : .gallery(focus: nil))
    }
    model.openedFrom = linked ? nil : openedFrom
    model.cameFromTogetherPage = linked
    if case .together = start {
      model.cameFromTogetherPage = true
      model.holdsStart = true
    }
    multiview = model
    setScreen(.multiview(start))
    model.start()
  }

  func openTile(_ id: String) {
    viewerActed = true
    if returning != nil { actedWhileReturning = true }
    guard case .multiview = screen, let multiview, let tile = multiview.enterFullScreen(id) else { return }
    let model = makePlayerModel(
      tile.video, player: tile.player, options: WatchOptions(showsOffer: false, savesPlace: !multiview.together.isOn), lender: multiview,
      session: nil
    )
    setScreen(.player(model, origin: .multiview))
  }

  func exitPressedOnSplit() {
    if case .player(_, .multiview) = screen { return handle(.leavePlayer(alert: nil)) }
    if let multiview {
      if multiview.closeControlsOnBack() { return }
      if let back = multiview.returnToPlayer() { return returnToVideo(back) }
    }
    handle(splitCameFromTogetherPage ? .launchTogether : .gallery(focus: nil))
  }

  private var playerOrigin: Origin? {
    if case let .player(_, origin) = screen, origin != .multiview { origin } else { nil }
  }

  func returnToMultiview() {
    guard let multiview else { return show(.gallery(focus: nil)) }
    retirePlayer()
    multiview.exitFullScreen()
    guard self.multiview === multiview else { return }
    setScreen(.multiview(.live(soundOn: multiview.soundID)))
  }

  func closeMultiview() {
    multiview?.close()
    multiview = nil
  }

  func keepMultiview(for next: Screen) {
    if case .multiview = next { return }
    closeMultiview()
  }

  func resumeHeldMultiview() -> Bool {
    guard let multiview else { return false }
    if case let .ready(catalog, _) = services.catalog.state,
       !multiview.hasLive(in: catalog, now: services.time.now) { return false }
    multiview.resume()
    return true
  }
}
