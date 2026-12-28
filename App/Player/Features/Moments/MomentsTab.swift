import AdAstraCore
import UIKit

@MainActor
final class MomentsTab: PlayerFeature {
  nonisolated static let title = "Moments"
  static let answerSeconds = 10

  private let context: any PlayerContext
  private let feed: MomentsFeed
  private let state = MomentsState()
  private let jump: MomentsJump
  private var lastLiveEdge: Date?
  private var reached: Date?
  private var secondsWaited = 0
  private var hasAnswer = false
  private lazy var controller = MomentsTabController(
    state: state, choose: { [weak self] in self?.choose($0) },
    chooseShortVersion: { [weak self] in self?.chooseShortVersion() }
  )

  var closePanel: () -> Void = {}

  static func mayHaveMoments(_ video: Video) -> Bool {
    video.launchID != nil || video.momentsURL != nil
  }

  /// True while Moments are on offer, and until the launch file has answered or `answerSeconds` have passed.
  var mayOffer: Bool {
    state.isOffered || (Self.mayHaveMoments(context.video) && !hasAnswer && secondsWaited < Self.answerSeconds)
  }

  var isOffered: Bool { state.isOffered }

  var chrome: PlayerChrome {
    var chrome = PlayerChrome()
    if state.isOffered { chrome.infoTabs = [controller] }
    return chrome
  }

  init(context: any PlayerContext) {
    self.context = context
    feed = MomentsFeed(video: context.video, store: context.services.launches)
    jump = MomentsJump(context: context)
    controller.opened = { [weak self] in self?.context.feature(MomentsLabel.self)?.leave() }
    refresh()
  }

  func handle(_ signal: PlayerSignal) {
    switch signal {
    case .tick:
      secondsWaited += 1
      refresh()
    case .catalog: refresh()
    default: break
    }
  }

  func close() {
    jump.close()
    feed.release()
  }

  private func choose(_ moment: Moment) {
    context.feature(StartOffer.self)?.close()
    context.feature(LiveOffer.self)?.close()
    jump.start(moment) { [weak self] in
      // By then the viewer can have another tab or a menu open, which `closePanel` would close.
      guard let self, controller.viewIfLoaded?.window != nil else { return }
      closePanel()
    }
  }

  private func chooseShortVersion() {
    guard let shortVersion = context.feature(ShortVersion.self) else { return }
    closePanel()
    if shortVersion.isRunning { shortVersion.stop() } else { shortVersion.begin() }
    refresh()
  }

  private func refresh() {
    let catalog = context.services.catalog.state.catalog
    feed.ask(in: catalog)
    let player = context.player
    let isLive = context.video.isLive
    let seekable = player.seekableRange
    let date = player.currentDate
    let moments: [Moment]
    if let file = feed.momentsFile {
      moments = Moments.list(from: file)
    } else {
      if isLive, let edge = Moments.liveEdge(currentDate: date, position: player.position, seekable: seekable) {
        lastLiveEdge = edge
      }
      if let date { reached = max(reached ?? date, date) }
      moments = Moments.list(
        from: feed.launchFile, isLive: isLive, liveEdge: lastLiveEdge, reached: reached,
        words: context.services.launchWords(for: context.video.launchID)
      )
    }
    let position = Moments.offset(position: player.position, isLive: isLive, seekable: seekable)
    state.update(
      moments: moments,
      watching: Moments.watching(in: moments, date: date, position: position),
      focus: Moments.firstFocus(in: moments, date: date, position: position),
      card: context.feature(ShortVersion.self)?.card
    )
    hasAnswer = hasAnswer || answered(by: catalog, isLive: isLive)
    if state.isOffered { controller.resize(for: AssistiveState.shared.textSize) }
  }

  /// A live video lists nothing until its edge is known, so a file that has lifted off and was read before then has not answered.
  private func answered(by catalog: Catalog?, isLive: Bool) -> Bool {
    let video = context.video
    if feed.momentsFile != nil { return true }
    if let file = feed.launchFile { return file.status != .liftedOff || !isLive || lastLiveEdge != nil }
    return catalog != nil && video.momentsURL == nil && catalog?.launchFileURL(of: video) == nil
  }
}
