import AdAstraCore
import SwiftUI

struct SettingsNotice: View {
  let model: AppModel
  @State private var words: NoticeWords
  @State private var clock = 0

  init(model: AppModel) {
    self.model = model
    _words = State(initialValue: NoticeWords(time: model.services.time))
  }

  private var now: Date {
    _ = clock
    return model.services.time.now
  }

  var body: some View {
    let live = model.services.offeredLive(at: now)
    Group {
      if !live.isEmpty {
        WatchLiveNotice(live: live, showsWords: words.isShowing, model: model)
      }
    }
    .padding(.top, 60)
    .frame(maxHeight: .infinity, alignment: .top)
    .focusSection()
    .padding(.trailing, StillRow.margin)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    .ignoresSafeArea()
    .onChange(of: live.isEmpty) { _, none in
      if none { words.hide() }
    }
    .task { await GoingLive.announce(services: model.services, whenLive: words.show) }
    .movesWithTime(services: model.services, clock: $clock)
  }
}
