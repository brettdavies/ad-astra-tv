import AdAstraCore
import SwiftUI
import UIKit

@MainActor
final class StartOffer: PlayerFeature {
  static let window: Double = 8

  private let context: any PlayerContext
  private var isSpent: Bool
  private var firstFrameAt: Date?

  private lazy var presenter: LiveOfferPresenter = .init(lifetime: LiveOffer.lifetime, actions: [shortVersion, keepWatching])
  private lazy var titleView: AnyView = .init(OfferTitle(state: presenter.title))
  private lazy var keepWatching: UIAction = .init(
    title: "Keep Watching", identifier: UIAction.Identifier("startOffer.keepWatching")
  ) { [weak self] _ in self?.presenter.close() }
  private lazy var shortVersion: UIAction = .init(
    title: InfoActions.title(for: .shortVersion, isLive: false), identifier: UIAction.Identifier("startOffer.shortVersion")
  ) { [weak self] _ in self?.startReel() }

  var chrome: PlayerChrome {
    var chrome = PlayerChrome()
    chrome.contextualActions = presenter.contextualActions
    if presenter.isOpen { chrome.overlay = titleView }
    return chrome
  }

  /// Saved places move while watching, so whether this video resumes is decided once, here.
  init(context: any PlayerContext) {
    self.context = context
    let video = context.video
    isSpent = video.isLive || video.kind != .broadcast || !context.options.showsOffer || context.fromMultiview
      || ResumePlace.place(in: context) != nil
  }

  func handle(_ signal: PlayerSignal) {
    let reel = context.feature(ShortVersion.self)
    if reel?.isRunning == true { spend() }
    switch signal {
    case .playback(.firstFrame) where firstFrameAt == nil:
      firstFrameAt = context.services.time.now
    case let .catalog(.wentLive(videos)) where videos.contains(where: { $0.id != context.video.id }):
      spend()
    case .tick:
      openIfDue(reel)
    default:
      break
    }
    presenter.handle(signal, context: context)
  }

  func close() {
    presenter.close()
  }

  private func openIfDue(_ reel: ShortVersion?) {
    guard !isSpent, let firstFrameAt else { return }
    guard context.services.time.now.timeIntervalSince(firstFrameAt) <= Self.window else { return spend() }
    guard reel?.isOffered == true else { return }
    isSpent = true
    presenter.open(
      title: context.video.shortTitle ?? context.video.title, showsLiveBadge: false,
      announcement: "Short Version is available."
    )
  }

  private func spend() {
    isSpent = true
    presenter.close()
  }

  private func startReel() {
    presenter.close()
    context.feature(ShortVersion.self)?.begin()
  }
}
