import AdAstraCore
import SwiftUI

struct SettingsNotice<Place: Hashable>: View {
  let model: AppModel
  let place: Place?
  let focus: FocusState<Place?>.Binding
  @State private var words: NoticeWords
  @State private var clock = 0

  init(model: AppModel, returnsTo place: Place?, in focus: FocusState<Place?>.Binding) {
    self.model = model
    self.place = place
    self.focus = focus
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
        WatchLiveNotice(live: live, showsWords: words.isShowing, model: model, returnsTo: place, in: focus)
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
