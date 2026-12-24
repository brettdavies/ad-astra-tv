import AdAstraCore
import SwiftUI

struct AllVideosScreen: View {
  let model: AppModel

  @FocusState private var focused: String?
  @State private var position = ScrollPosition()
  @State private var pendingFocus: String?
  @State private var returnTarget: String?
  @State private var lastStill: String?
  @State private var lastMenu: String?
  @State private var atTop = true
  @State private var clock = 0
  @State private var words: NoticeWords
  @Environment(\.dynamicTypeSize) private var textSize

  init(model: AppModel, focus: String?) {
    self.model = model
    let services = model.services
    let page = services.launchPage(model.launchChoice, at: services.time.now, calendar: .autoupdatingCurrent)
    let held = focus.flatMap { id in page.videos.contains { $0.id == id } ? id : nil }
    _pendingFocus = State(initialValue: held)
    _returnTarget = State(initialValue: held)
    _lastStill = State(initialValue: held)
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
    let page = services.launchPage(model.launchChoice, at: now, calendar: calendar)
    let list = page.videos
    let isDimmed = TroubleRules.dimsStills(in: state)
    let live = isDimmed ? [] : list.filter(\.isLive)
    let groups = MonthGroups.groups(from: list, calendar: calendar, byYear: page.groupsByYear)
    let target = isDimmed ? nil : stillToReturnTo(in: list)
    let menus = isDimmed ? [] : LaunchMenus.shownIDs(on: page)
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        AllVideosHeader(
          page: page, isDimmed: isDimmed, notice: TroubleRules.notice(for: state, filters: filters, now: now),
          filters: filtersBinding, focus: $focused, choose: { choose($0, now: now, calendar: calendar) },
          onNoticeButton: { services.perform($0) }
        )
        AllVideosGrid(
          groups: groups, isDimmed: isDimmed, now: now, calendar: calendar, places: services.savedPlaces,
          showsDates: page.groupsByYear, returnTarget: target, focus: $focused, onAppearing: focusIfReturning,
          onSelect: { play($0) }
        )
      }
      .padding(.horizontal, StillRow.margin)
      .padding(.bottom, 60)
    }
    .scrollPosition($position)
    .defaultFocus(
      $focused, LaunchMenus.defaultFocus(lastMenu: lastMenu, shown: menus, still: target), priority: .userInitiated
    )
    .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < 1 } action: { _, new in
      atTop = new
    }
    .overlay(alignment: .topTrailing) { liveNotice(live) }
    .background(Palette.nearBlack.ignoresSafeArea())
    .ignoresSafeArea()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("allVideosScreen")
    .onExitCommand { back(groups: groups, hasYearMenu: page.showsYearMenu && !isDimmed) }
    .onPlayPauseCommand { if let id = focused, let video = list.first(where: { $0.id == id }) { play(video) } }
    .task(id: returnTarget.flatMap { id in list.contains { $0.id == id } ? id : nil }) {
      guard let id = returnTarget, list.contains(where: { $0.id == id }) else { return }
      position.scrollTo(id: id, anchor: .center)
      returnTarget = nil
    }
    .onChange(of: isDimmed) { _, dimmed in
      if dimmed { position.scrollTo(edge: .top) }
    }
    .onChange(of: page.choice) { _, effective in
      if model.launchChoice != effective { model.launchChoice = effective }
    }
    .onChange(of: focused) { _, new in
      guard let new else { return }
      if new.hasPrefix(LaunchMenus.idPrefix) {
        lastMenu = new
      } else {
        lastStill = new
        lastMenu = nil
      }
    }
    .feedsLiveNotice(words, services: services, hasLive: !live.isEmpty, arrivedFromTrouble: false)
    .movesWithTime(services: services, clock: $clock)
  }

  private var filtersBinding: Binding<VideoFilters> {
    Binding(get: { services.preferences.filters }, set: { services.preferences.filters = $0 })
  }

  private func stillToReturnTo(in list: [Video]) -> String? {
    lastStill.flatMap { id in list.contains { $0.id == id } ? id : nil } ?? list.first?.id
  }

  private func choose(_ choice: LaunchChoice, now: Date, calendar: Calendar) {
    let next = services.launchPage(choice, at: now, calendar: calendar)
    model.launchChoice = next.choice
    lastStill = nil
    Announcer.post("\(next.countLabel).")
  }

  private func back(groups: [MonthGroup], hasYearMenu: Bool) {
    let destination = AllVideosBack.destination(
      focused: focused, groups: groups, columns: AllVideosGrid.columnCount(for: textSize), hasYearMenu: hasYearMenu
    )
    guard destination == .top else { return model.handle(.gallery(focus: .allVideos)) }
    withTransaction(Transaction(animation: nil)) { position.scrollTo(edge: .top) }
    lastStill = nil
    focused = LaunchMenus.yearID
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
