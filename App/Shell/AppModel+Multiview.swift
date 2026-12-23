import AdAstraCore
import SwiftUI

extension AppModel {
  func showMultiview(_ start: MultiviewStart, showsStill: Bool) {
    retirePlayer()
    closeMultiview()
    let live = services.catalog.state.catalog.map { OpeningRules.liveVideos(in: $0, now: services.time.now) } ?? []
    let mode = services.preferences.multiviewMode
    let session =
      switch start {
      case let .live(id): MultiviewSession(live: live, soundOn: id, mode: mode)
      case let .with(video): MultiviewSession(live: live, first: video, mode: mode)
      }
    guard !session.videos.isEmpty else { return show(.gallery(focus: nil)) }
    let model = MultiviewModel(services: services, session: session) { [weak self] in
      self?.show(.gallery(focus: nil))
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
      tile.video, player: tile.player, options: WatchOptions(showsOffer: false), lender: multiview, session: nil
    )
    setScreen(.player(model, origin: .multiview))
  }

  func exitPressedOnSplit() {
    if case .player(_, .multiview) = screen {
      handle(.leavePlayer(alert: nil))
    } else {
      handle(.gallery(focus: nil))
    }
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
