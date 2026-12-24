import AdAstraCore
import UIKit

@MainActor
final class MomentsTab: PlayerFeature {
  private let context: any PlayerContext
  private let feed: MomentsFeed
  private let state = MomentsState()
  private let jump: MomentsJump
  private var lastLiveEdge: Date?
  private var reached: Date?
  private lazy var controller = MomentsTabController(state: state) { [weak self] in self?.jump.start($0) }

  var chrome: PlayerChrome {
    var chrome = PlayerChrome()
    if state.isOffered { chrome.infoTabs = [controller] }
    return chrome
  }

  init(context: any PlayerContext) {
    self.context = context
    feed = MomentsFeed(video: context.video, store: context.services.launches)
    jump = MomentsJump(context: context)
    refresh()
  }

  func handle(_ signal: PlayerSignal) {
    switch signal {
    case .tick, .catalog: refresh()
    default: break
    }
  }

  func close() {
    jump.close()
    feed.release()
  }

  private func refresh() {
    feed.ask(in: context.services.catalog.state.catalog)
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
      focus: Moments.firstFocus(in: moments, date: date, position: position)
    )
    if state.isOffered { controller.resize(for: AssistiveState.shared.textSize) }
  }
}
