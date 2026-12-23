import AdAstraCore
import SwiftUI
import UIKit

@MainActor
final class LiveOffer: PlayerFeature {
  static let lifetime: Double = 8

  private let context: any PlayerContext
  private var barVisible = false
  private var jump: Task<Void, Never>?

  private lazy var presenter: LiveOfferPresenter = .init(lifetime: Self.lifetime, actions: [fromStart, keepWatching])
  private lazy var titleView: AnyView = .init(OfferTitle(state: presenter.title))
  private lazy var keepWatching: UIAction = .init(
    title: "Keep Watching", identifier: UIAction.Identifier("liveOffer.keepWatching")
  ) { [weak self] _ in self?.presenter.close() }
  private lazy var fromStart: UIAction = .init(
    title: InfoActions.title(for: .fromStart, isLive: true), identifier: UIAction.Identifier("liveOffer.fromStart")
  ) { [weak self] _ in self?.watchFromStart() }
  private lazy var watchLiveItem: UIAction = .init(
    title: InfoActions.title(for: .watchLive, isLive: true),
    image: UIImage(systemName: "dot.radiowaves.left.and.right"),
    identifier: UIAction.Identifier("liveOffer.watchLive")
  ) { [weak self] _ in self?.watchLive() }

  var chrome: PlayerChrome {
    var chrome = PlayerChrome()
    chrome.contextualActions = presenter.contextualActions
    if presenter.isOpen { chrome.overlay = titleView }
    guard context.video.isLive else { return chrome }
    chrome.infoActions[.fromStart] = { [weak self] in self?.watchFromStart() }
    guard let label = LiveEdge.label(secondsBehind: secondsBehind) else { return chrome }
    chrome.subtitle = label
    chrome.infoActions[.watchLive] = { [weak self] in self?.watchLive() }
    chrome.menuItems = [watchLiveItem]
    return chrome
  }

  init(context: any PlayerContext) {
    self.context = context
    guard context.video.isLive, context.options.showsOffer else { return }
    presenter.open(
      title: context.video.shortTitle ?? context.video.title,
      showsLiveBadge: true,
      announcement: "\(context.video.title) is live."
    )
  }

  func handle(_ signal: PlayerSignal) {
    switch signal {
    case let .transportBar(visible):
      barVisible = visible
      presenter.update(isPlaying: isPlaying, barVisible: visible)
    case .tick:
      presenter.tick(isPlaying: isPlaying, barVisible: barVisible, holdsTimers: AssistiveState.shared.holdsTimers)
    case .playback(.state):
      presenter.update(isPlaying: isPlaying, barVisible: barVisible)
    case .actionsDismissed:
      presenter.dismissIfShowing()
    case let .catalog(.wentLive(videos)) where videos.contains(where: { $0.id != context.video.id }):
      presenter.close()
    default:
      break
    }
  }

  func close() {
    jump?.cancel()
    presenter.close()
  }

  private var isPlaying: Bool { context.player.state == .playing }

  private var secondsBehind: Double? {
    LiveEdge.secondsBehind(position: context.player.position, seekable: context.player.seekableRange)
  }

  private func watchFromStart() {
    presenter.close()
    seek { range in LiveEdge.start(of: range) }
  }

  private func watchLive() {
    presenter.close()
    seek { range in LiveEdge.target(in: range) }
  }

  private func seek(to target: @escaping (ClosedRange<Double>) -> Double) {
    jump?.cancel()
    jump = Task { [weak self] in
      guard let player = self?.context.player, let range = player.seekableRange else { return }
      _ = await player.seek(to: target(range), tolerance: LiveEdge.tolerance)
    }
  }
}
