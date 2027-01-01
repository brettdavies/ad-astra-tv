import AdAstraCore
import SwiftUI
import UIKit

@MainActor
final class GoLiveOffer: PlayerFeature {
  static let lifetime: Double = 15

  private let context: any PlayerContext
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
    chrome.show(presenter)
    if presenter.isOpen { chrome.overlay = titleView }
    if newestLive != nil {
      // The Info panel of a livestream has its places taken, so a second one is offered in the bar alone.
      if !context.video.isLive { chrome.infoActions[.watchLive] = { [weak self] in self?.openNewestLive() } }
      chrome.menuItems = [watchLiveItem]
    }
    return chrome
  }

  init(context: any PlayerContext) {
    self.context = context
  }

  func handle(_ signal: PlayerSignal) {
    presenter.handle(signal, context: context)
    switch signal {
    case let .catalog(.wentLive(videos)):
      offer(videos)
    case let .catalog(.ended(videos)), let .catalog(.removed(videos)):
      withdraw(ifIn: videos)
    case .tick:
      withdrawIfNotOffered()
    default:
      break
    }
  }

  func close() {
    presenter.close()
  }

  private var isPlaying: Bool { context.player.state == .playing }

  private var live: OfferedLive {
    context.services.offeredLive(at: context.services.time.now) { $0.id != context.video.id }
  }

  /// Behind the live edge, Watch Live on a livestream takes the viewer to that edge.
  private var newestLive: Video? {
    context.video.isLive && isBehind ? nil : live.videos.first
  }

  private var isBehind: Bool {
    let seconds = LiveEdge.secondsBehind(position: context.player.position, seekable: context.player.seekableRange)
    return LiveEdge.label(secondsBehind: seconds) != nil
  }

  private func offer(_ videos: [Video]) {
    guard let video = videos.first(where: { $0.id != context.video.id && !seen.contains($0.id) }) else { return }
    seen.insert(video.id)
    offered = video
    presenter.open(
      title: "\(video.shortName) is live",
      showsLiveBadge: false,
      announcement: "\(video.title) is live."
    )
    presenter.update(isPlaying: isPlaying)
  }

  private func withdrawIfNotOffered() {
    guard let offered, !live.videos.contains(where: { $0.id == offered.id }) else { return }
    withdraw(ifIn: [offered])
  }

  private func withdraw(ifIn videos: [Video]) {
    guard let offered, videos.contains(where: { $0.id == offered.id }) else { return }
    self.offered = nil
    presenter.withdraw(at: context.services.time.now)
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
