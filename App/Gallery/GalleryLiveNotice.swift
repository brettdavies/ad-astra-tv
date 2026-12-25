import AdAstraCore
import SwiftUI

extension View {
  func feedsLiveNotice(
    _ words: NoticeWords, services: AppServices, hasLive: Bool, arrivedFromTrouble: Bool
  ) -> some View {
    modifier(LiveNoticeFeed(words: words, services: services, hasLive: hasLive, arrivedFromTrouble: arrivedFromTrouble))
  }

  func announcesGoingLive(services: AppServices) -> some View {
    task { await GoingLive.announce(services: services, whenLive: {}) }
  }
}

private struct LiveNoticeFeed: ViewModifier {
  let words: NoticeWords
  let services: AppServices
  let hasLive: Bool
  let arrivedFromTrouble: Bool

  private var isFresh: Bool {
    if case .ready(_, .fresh) = services.catalog.state { true } else { false }
  }

  func body(content: Content) -> some View {
    content
      .onChange(of: hasLive) { _, has in
        if !has { words.hide() }
      }
      .onChange(of: isFresh) { was, now in
        if now, !was, hasLive { words.show() }
      }
      .task {
        if arrivedFromTrouble, hasLive { words.show() }
        await announceGoingLive()
      }
  }

  private func announceGoingLive() async {
    await GoingLive.announce(services: services, whenLive: words.show)
  }
}

private enum GoingLive {
  @MainActor
  static func announce(services: AppServices, whenLive: () -> Void) async {
    for await event in services.catalog.events() {
      guard case let .wentLive(videos) = event, let newest = videos.first else { continue }
      whenLive()
      Announcer.post("\(newest.shortTitle ?? newest.title) is live.")
    }
  }
}
