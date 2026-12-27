import AdAstraCore
import SwiftUI

@MainActor
final class HeadsUpOverlay: PlayerFeature {
  static var announce: @MainActor (String) -> Void = { Announcer.post($0) }

  let state = HeadsUpState()
  private let context: any PlayerContext
  private let feed: MomentsFeed?
  private var announcer = HeadsUpAnnouncer()
  private var barVisible = false
  private lazy var capsule = AnyView(HeadsUpCapsule(state: state))

  var chrome: PlayerChrome {
    var chrome = PlayerChrome()
    if feed != nil { chrome.overlay = capsule }
    return chrome
  }

  init(context: any PlayerContext) {
    self.context = context
    let video = context.video
    feed = video.isLive && video.launchID != nil
      ? MomentsFeed(video: video, store: context.services.launches) : nil
    update()
  }

  func handle(_ signal: PlayerSignal) {
    switch signal {
    case .tick, .catalog:
      update()
    case let .transportBar(visible):
      barVisible = visible
      update()
    default:
      break
    }
  }

  func close() {
    feed?.release()
  }

  private func update() {
    guard let feed else { return }
    feed.ask(in: context.services.catalog.state.catalog)
    let file = feed.launchFile
    let launchWords = context.services.launchWords(for: context.video.launchID)
    if let words = announcer.words(status: file?.status, title: context.video.title, words: launchWords) {
      Self.announce(words)
    }
    let label = context.player.currentDate.flatMap {
      HeadsUp.label(file: file, pictureDate: $0, now: context.services.time.now, words: launchWords)
    }
    if state.part == nil { state.part = context.feature(ShortVersion.self)?.state }
    state.show(barVisible ? label : nil)
  }
}
