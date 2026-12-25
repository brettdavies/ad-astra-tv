import AdAstraCore
import Observation
import SwiftUI
import UIKit

@MainActor @Observable
final class VideosTabState {
  let services: AppServices
  let playingID: String
  var now: Date
  @ObservationIgnored var onChoose: (Video) -> Void = { _ in }

  init(services: AppServices, playingID: String) {
    self.services = services
    self.playingID = playingID
    now = services.time.now
  }
}

@MainActor
final class VideosTab: PlayerFeature {
  private let context: any PlayerContext
  private let state: VideosTabState
  private let controller: UIHostingController<VideosTabView>
  private var shownIDs: [String] = []

  var chrome: PlayerChrome { PlayerChrome(infoTabs: [controller]) }

  init(context: any PlayerContext) {
    self.context = context
    state = VideosTabState(services: context.services, playingID: context.video.id)
    controller = UIHostingController(rootView: VideosTabView(state: state))
    controller.title = "Videos"
    controller.view.backgroundColor = .clear
    controller.safeAreaRegions = []
    state.onChoose = { [weak self] in self?.choose($0) }
    applySize()
  }

  func handle(_ signal: PlayerSignal) {
    guard case .tick = signal else { return }
    refreshIfRowChanged()
    applySize()
  }

  func close() {}

  private func choose(_ video: Video) {
    if video.id == context.video.id {
      controller.dismiss(animated: true)
      return
    }
    controller.dismiss(animated: false)
    context.request(.watch(video, WatchOptions()))
  }

  private func refreshIfRowChanged() {
    let now = state.services.time.now
    let ids = state.services.galleryRow(at: now).map(\.id)
    guard ids != shownIDs else { return }
    shownIDs = ids
    state.now = now
  }

  private func applySize() {
    let size = CGSize(width: VideosTabView.width, height: VideosTabView.height(largeText: largeText))
    if controller.preferredContentSize != size { controller.preferredContentSize = size }
  }

  private var largeText: Bool { AssistiveState.shared.textSize.isAccessibilitySize }
}
