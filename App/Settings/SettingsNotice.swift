import AdAstraCore
import SwiftUI

struct SettingsNotice: View {
  static let regionWidth: CGFloat = 740

  let model: AppModel
  @State private var words: NoticeWords

  init(model: AppModel) {
    self.model = model
    _words = State(
      initialValue: NoticeWords(time: model.services.time, holdsTimers: { AssistiveState.shared.holdsTimers })
    )
  }

  private var live: [Video] {
    model.services.catalog.state.catalog.map { OpeningRules.liveVideos(in: $0, now: model.services.time.now) } ?? []
  }

  var body: some View {
    let live = live
    Group {
      if let newest = live.first {
        LiveNotice(name: newest.shortTitle ?? newest.title, showsWords: words.isShowing) {
          if let request = AppRequest.watchLive(live) { model.handle(request) }
        }
      }
    }
    .padding(.top, 60)
    .frame(width: Self.regionWidth, alignment: .trailing)
    .frame(maxHeight: .infinity, alignment: .top)
    .focusSection()
    .padding(.trailing, StillRow.margin)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    .ignoresSafeArea()
    .onChange(of: live.isEmpty) { _, none in
      if none { words.hide() }
    }
    .task {
      for await event in model.services.catalog.events() {
        guard case let .wentLive(videos) = event, let newest = videos.first else { continue }
        words.show()
        Announcer.post("\(newest.shortTitle ?? newest.title) is live.")
      }
    }
  }
}
