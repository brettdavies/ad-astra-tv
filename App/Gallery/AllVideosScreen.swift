import AdAstraCore
import SwiftUI

struct AllVideosScreen: View {
  let model: AppModel

  @FocusState private var focused: String?
  @State private var position = ScrollPosition()
  @State private var pendingFocus: String?
  @State private var atTop = true
  @State private var clock = 0
  @State private var words: NoticeWords
  private let returnTarget: String?

  init(model: AppModel, focus: String?) {
    self.model = model
    returnTarget = focus
    _pendingFocus = State(initialValue: focus)
    _words = State(
      initialValue: NoticeWords(time: model.services.time, holdsTimers: { AssistiveState.shared.holdsTimers })
    )
  }

  private var services: AppServices { model.services }

  private var now: Date {
    _ = clock
    return services.time.now
  }

  var body: some View {
    let now = now
    let calendar = Calendar.autoupdatingCurrent
    let state = services.catalog.state
    let filters = services.preferences.filters
    let list = services.fullList(at: now)
    let isDimmed = TroubleRules.dimsStills(in: state)
    let live = isDimmed ? [] : list.filter(\.isLive)
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        header(notice: TroubleRules.notice(for: state, filters: filters, now: now), isDimmed: isDimmed)
        AllVideosGrid(
          groups: MonthGroups.groups(from: list, calendar: calendar), isDimmed: isDimmed, now: now,
          calendar: calendar, places: services.savedPlaces, focus: $focused, onAppearing: focusIfReturning,
          onSelect: { model.handle(.watch($0, WatchOptions())) }
        )
      }
      .padding(.horizontal, StillRow.margin)
      .padding(.bottom, 60)
    }
    .scrollPosition($position)
    .defaultFocus($focused, isDimmed ? nil : returnTarget ?? list.first?.id, priority: .userInitiated)
    .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < 1 } action: { _, new in
      atTop = new
    }
    .overlay(alignment: .topTrailing) { liveNotice(live) }
    .background(Palette.nearBlack.ignoresSafeArea())
    .ignoresSafeArea()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("allVideosScreen")
    .onExitCommand { model.handle(.gallery(focus: .allVideos)) }
    .onPlayPauseCommand { if let id = focused, let video = list.first(where: { $0.id == id }) { play(video) } }
    .task(id: returnTarget.flatMap { id in list.contains { $0.id == id } ? id : nil }) {
      guard let id = returnTarget, list.contains(where: { $0.id == id }) else { return }
      position.scrollTo(id: id, anchor: .center)
    }
    .onChange(of: isDimmed) { _, dimmed in
      if dimmed { position.scrollTo(edge: .top) }
    }
    .feedsLiveNotice(words, services: services, hasLive: !live.isEmpty, arrivedFromTrouble: false)
    .movesWithTime(services: services, clock: $clock)
  }

  private func header(notice: TroubleNotice?, isDimmed: Bool) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: GlassMetrics.buttonSpacing) {
        if !isDimmed { FilterButtons(filters: filtersBinding) }
      }
      .frame(minHeight: GlassMetrics.buttonHeight, alignment: .leading)
      .padding(.top, 60)
      .focusSection()
      Text("All Videos")
        .typeStyle(.title1)
        .foregroundStyle(Palette.coolWhite)
        .accessibilityAddTraits(.isHeader)
        .padding(.top, 32)
        .padding(.bottom, 34)
      if let notice {
        TroubleNoticeView(notice: notice, wantsFocus: notice.button == .tryAgain) { services.perform($0) }
          .padding(.bottom, 40)
      }
    }
  }

  private var filtersBinding: Binding<VideoFilters> {
    Binding(get: { services.preferences.filters }, set: { services.preferences.filters = $0 })
  }

  @ViewBuilder private func liveNotice(_ live: [Video]) -> some View {
    if let newest = live.first, words.isShowing || atTop {
      LiveNotice(name: newest.shortTitle ?? newest.title, showsWords: words.isShowing) {
        if let request = AppRequest.watchLive(live) { model.handle(request) }
      }
      .padding(.top, 60)
      .padding(.trailing, StillRow.margin)
      .focusSection()
    }
  }

  private func focusIfReturning(_ id: String) {
    guard pendingFocus == id else { return }
    pendingFocus = nil
    focused = id
  }

  private func play(_ video: Video) {
    model.handle(.watch(video, WatchOptions()))
  }
}
