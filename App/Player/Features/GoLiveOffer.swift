import AdAstraCore
import SwiftUI
import UIKit

@MainActor
final class GoLiveOffer: PlayerFeature {
  static let lifetime: Double = 15

  private let context: any PlayerContext
  private var barVisible = false
  private var offered: Video?
  private var seen: Set<String> = []

  private lazy var presenter: LiveOfferPresenter = .init(lifetime: Self.lifetime, actions: [watchLive, keepWatching])
  private lazy var titleView: AnyView = .init(OfferTitle(state: presenter.title))
  private lazy var keepWatching: UIAction = .init(
    title: "Keep Watching", identifier: UIAction.Identifier("goLiveOffer.keepWatching")
  ) { [weak self] _ in self?.presenter.close() }
  private lazy var watchLive: UIAction = .init(
    title: InfoActions.title(for: .watchLive, isLive: false),
    identifier: UIAction.Identifier("goLiveOffer.watchLive")
  ) { [weak self] _ in self?.openOffered() }
  private lazy var watchLiveItem: UIAction = .init(
    title: InfoActions.title(for: .watchLive, isLive: false),
    image: UIImage(systemName: "dot.radiowaves.left.and.right"),
    identifier: UIAction.Identifier("goLiveOffer.menuWatchLive")
  ) { [weak self] _ in self?.openNewestLive() }

  var chrome: PlayerChrome {
    var chrome = PlayerChrome()
    chrome.contextualActions = presenter.contextualActions
    if presenter.isOpen { chrome.overlay = titleView }
    if newestLive != nil {
      chrome.infoActions[.watchLive] = { [weak self] in self?.openNewestLive() }
      chrome.menuItems = [watchLiveItem]
    }
    return chrome
  }

  init(context: any PlayerContext) {
    self.context = context
  }

  func handle(_ signal: PlayerSignal) {
    switch signal {
    case let .catalog(.wentLive(videos)):
      offer(videos)
    case let .catalog(.ended(videos)), let .catalog(.removed(videos)):
      withdraw(ifIn: videos)
    case let .transportBar(visible):
      barVisible = visible
      presenter.update(isPlaying: isPlaying, barVisible: visible)
    case .tick:
      presenter.tick(isPlaying: isPlaying, barVisible: barVisible, holdsTimers: AssistiveState.shared.holdsTimers)
    case .playback(.state):
      presenter.update(isPlaying: isPlaying, barVisible: barVisible)
    case .actionsDismissed:
      presenter.dismissIfShowing()
    default:
      break
    }
  }

  func close() {
    presenter.close()
  }

  private var isPlaying: Bool { context.player.state == .playing }

  private var newestLive: Video? {
    guard !context.video.isLive else { return nil }
    let catalog: Catalog? =
      switch context.services.catalog.state {
      case let .ready(catalog, _): catalog
      case let .noConnection(catalog): catalog
      default: nil
      }
    guard let catalog else { return nil }
    return VideoList.videos(in: catalog, filters: VideoFilters(), now: context.services.time.now)
      .first { $0.isLive && $0.id != context.video.id }
  }

  private func offer(_ videos: [Video]) {
    guard let video = videos.first(where: { $0.id != context.video.id && !seen.contains($0.id) }) else { return }
    seen.insert(video.id)
    offered = video
    presenter.open(
      title: "\(video.shortTitle ?? video.title) is live",
      showsLiveBadge: false,
      announcement: "\(video.title) is live."
    )
    presenter.update(isPlaying: isPlaying, barVisible: barVisible)
  }

  private func withdraw(ifIn videos: [Video]) {
    guard let offered, videos.contains(where: { $0.id == offered.id }) else { return }
    self.offered = nil
    presenter.close()
  }

  private func openOffered() {
    presenter.close()
    guard let offered else { return }
    context.request(.watch(offered, WatchOptions(showsOffer: false)))
  }

  private func openNewestLive() {
    guard let video = newestLive else { return }
    context.request(.watch(video, WatchOptions(showsOffer: false)))
  }
}
