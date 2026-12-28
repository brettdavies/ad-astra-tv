import AdAstraCore
import SwiftUI
import UIKit

@MainActor
final class LiveOffer: PlayerFeature {
  static let lifetime: Double = 8

  private let context: any PlayerContext
  private var jump: Task<Void, Never>?

  private lazy var presenter: LiveOfferPresenter = .init(lifetime: Self.lifetime, actions: actions)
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

  var isOver: Bool { !presenter.isOpen }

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
      title: context.video.shortName,
      showsLiveBadge: true,
      announcement: "\(context.video.title) is live."
    )
  }

  func handle(_ signal: PlayerSignal) {
    if shortVersion?.isRunning == true { presenter.close() }
    if case .backHidesBar = signal { presenter.close() }
    presenter.setActions(actions)
    presenter.handle(signal, context: context)
    if case let .catalog(.wentLive(videos)) = signal, videos.contains(where: { $0.id != context.video.id }) {
      presenter.close()
    }
  }

  func close() {
    jump?.cancel()
    presenter.close()
  }

  private var shortVersion: ShortVersion? { context.feature(ShortVersion.self) }

  private var actions: [UIAction] {
    guard let shortVersion, shortVersion.isOffered, let title = shortVersion.card?.offer else { return [fromStart, keepWatching] }
    return [fromStart, catchUp(title), keepWatching]
  }

  private func catchUp(_ title: String) -> UIAction {
    UIAction(title: title, identifier: UIAction.Identifier("liveOffer.catchUp")) { [weak self] _ in self?.startCatchUp() }
  }

  private var secondsBehind: Double? {
    LiveEdge.secondsBehind(position: context.player.position, seekable: context.player.seekableRange)
  }

  private func startCatchUp() {
    presenter.close()
    shortVersion?.begin()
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
