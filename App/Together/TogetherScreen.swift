import AdAstraCore
import SwiftUI

struct TogetherScreen: View {
  private static let headerID = "header"

  let model: AppModel

  @FocusState private var focused: String?
  @State private var position = ScrollPosition()
  @State private var lastStill: String?
  @State private var lastMenu: String?
  @State private var atTop = true
  @State private var nudges = 0
  @State private var noticeHasFocus = false
  @State private var clock = 0
  @State private var words: NoticeWords
  /// Read before the page shows: the focus engine's first choice, a still, would take its place.
  @State private var placeToReturnTo: String?
  @Environment(\.dynamicTypeSize) private var textSize

  init(model: AppModel) {
    self.model = model
    _words = State(initialValue: NoticeWords(time: model.services.time))
    _placeToReturnTo = State(initialValue: model.together?.placeToReturnTo)
  }

  private var services: AppServices { model.services }

  private var now: Date {
    _ = clock
    return services.time.now
  }

  var body: some View {
    if let together = model.together {
      content(together)
    } else {
      Palette.nearBlack.ignoresSafeArea()
    }
  }

  private func content(_ together: TogetherModel) -> some View {
    let now = now
    let calendar = Calendar.autoupdatingCurrent
    let state = services.catalog.state
    let isDimmed = TroubleRules.dimsStills(in: state)
    let page = services.togetherPage(together.choice, mode: together.mode, at: now, calendar: calendar)
    let plan = together.plan(on: page, in: state.catalog, isDimmed: isDimmed)
    let live = isDimmed ? [] : liveVideos(at: now)
    let still = isDimmed ? nil : stillToReturnTo(on: page)
    let listTarget = plan.canStart ? TogetherLayout.startID : plan.chosen.first.map { TogetherLayout.rowID($0.id) }
    let syncKey = plan.start.map(\.id) + [String(state.catalog?.generatedAt.timeIntervalSince1970 ?? 0)]
    return HStack(alignment: .top, spacing: 0) {
      pictures(together, page: page, isDimmed: isDimmed, still: still)
      TogetherList(
        plan: plan, removedLine: together.removedLine, apartLine: model.togetherApartLine, nudges: nudges,
        focus: $focused, defaultTarget: listTarget,
        top: TogetherLayout.listTop(for: textSize, hasNotice: !live.isEmpty),
        onRemove: { remove($0, plan: plan, together) }, onStart: { model.startTogether() },
        onUpFromTop: { moveToMenus(page: page, live: live) }
      )
    }
    .overlay(alignment: .topTrailing) { liveNotice(live) }
    .onChange(of: live.isEmpty) { leaveEndedNotice(together, still: still) }
    .background(Palette.nearBlack.ignoresSafeArea())
    .ignoresSafeArea()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("togetherScreen")
    .onBack { back(page: page, isDimmed: isDimmed) }
    .onPlayPauseCommand { if plan.canStart || isDimmed { model.startTogether() } else { askForMore(together, plan: plan) } }
    .onChange(of: isDimmed) { _, dimmed in
      if dimmed { position.scrollTo(edge: .top) }
    }
    .onChange(of: page.choice) { _, effective in
      if together.choice != effective { together.choice = effective }
    }
    .onChange(of: focused) { _, new in
      guard let new else { return }
      noticeHasFocus = new == AllVideosScreen.noticeID
      if noticeHasFocus { return }
      if new.hasPrefix(LaunchMenus.idPrefix) {
        lastMenu = new
      } else {
        lastMenu = nil
        together.placeToReturnTo = new
        if !TogetherLayout.isList(new) { lastStill = new }
      }
    }
    .onChange(of: syncKey, initial: true) { model.syncTogetherFiles() }
    .task { await takeFirstFocus(together, plan: plan, page: page, still: still, listTarget: listTarget) }
    .feedsLiveNotice(words, services: services, hasLive: !live.isEmpty)
    .movesWithTime(services: services, clock: $clock)
  }

  private func takeFirstFocus(
    _ together: TogetherModel, plan: TogetherPlan, page: LaunchPage, still: String?, listTarget: String?
  ) async {
    await Task.yield()
    if let place = placeToReturnTo {
      if still != nil, page.videos.contains(where: { $0.id == place }) {
        // A still far down the lazy grid can take focus only once it is drawn.
        position.scrollTo(id: place, anchor: .center)
        try? await Task.sleep(for: .milliseconds(100))
        focused = place
      } else {
        focused = TogetherLayout.isList(place) ? listPlace(place, plan: plan) ?? listTarget ?? still : still
      }
    } else {
      let startsInList = together.hasStarted || (plan.canStart && !plan.chosen.isEmpty)
      focused = startsInList ? listTarget ?? still : still
    }
    // Focus on a picture scrolls the large header away, once the focus has moved.
    try? await Task.sleep(for: .milliseconds(100))
    if let focused, !TogetherLayout.isList(focused), focused == page.videos.first?.id { showHeader() }
  }

  private func listPlace(_ place: String, plan: TogetherPlan) -> String? {
    let places = (plan.canStart ? [TogetherLayout.startID] : []) + plan.chosen.map { TogetherLayout.rowID($0.id) }
    return places.first { $0 == place }
  }

  private func pictures(_ together: TogetherModel, page: LaunchPage, isDimmed: Bool, still: String?) -> some View {
    let now = now
    let calendar = Calendar.autoupdatingCurrent
    let menus = isDimmed ? [] : LaunchMenus.shownIDs(on: page)
    let chosen = together.choices.ids
    return ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        TogetherHeader(
          page: page, isDimmed: isDimmed,
          notice: TroubleRules.notice(for: services.catalog.state, filters: services.preferences.filters, now: now),
          focus: $focused, choose: { choose($0, together, now: now, calendar: calendar) },
          chooseKind: { choose(kind: $0, together) }, onNoticeButton: { await services.perform($0) }
        )
        .id(Self.headerID)
        AllVideosGrid(
          groups: MonthGroups.groups(from: page.videos, calendar: calendar, byYear: page.groupsByYear),
          isDimmed: isDimmed, now: now, calendar: calendar, places: nil, returnTarget: still,
          focus: $focused, onAppearing: { _ in }, onSelect: { press($0, together) },
          columnCount: TogetherLayout.columns(for: textSize),
          chosenPosition: { id in chosen.firstIndex(of: id).map { $0 + 1 } },
          fadesUnchosen: chosen.count >= TogetherChoices.limit,
          landing: landingNamer(kind: page.kind)
        )
        .id(page.kind)
      }
      .padding(.leading, StillRow.margin)
      .padding(.bottom, 60)
    }
    .frame(width: TogetherLayout.listX(for: textSize))
    .scrollPosition($position)
    .defaultFocus(
      $focused, LaunchMenus.defaultFocus(lastMenu: lastMenu, shown: menus, still: still), priority: .userInitiated
    )
    .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < 1 } action: { _, new in
      atTop = new
    }
  }

  private func liveVideos(at now: Date) -> [Video] {
    services.catalog.state.catalog.map { OpeningRules.liveVideos(in: $0, now: now) } ?? []
  }

  private func stillToReturnTo(on page: LaunchPage) -> String? {
    lastStill.flatMap { id in page.videos.contains { $0.id == id } ? id : nil } ?? page.videos.first?.id
  }

  private func landingNamer(kind: LandingKind?) -> (Video) -> StillRowItem.Landing? {
    guard let kind else { return { _ in nil } }
    let launches = Dictionary(
      (services.catalog.state.catalog?.launches ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }
    )
    let usesTerms = services.preferences.spaceflightTerms
    return { video in
      guard let launch = video.launchID.flatMap({ launches[$0] }) else { return nil }
      let words = LaunchWords(usesTerms: usesTerms, launch: launch)
      return LandingRules.title(in: launch, kind: kind).map { StillRowItem.Landing(title: $0, words: words) }
    }
  }

  private func choose(kind: LandingKind, _ together: TogetherModel) {
    together.change(to: kind, in: services.catalog.state.catalog)
    forgetPlace(together)
    if let words = together.removedLine { Announcer.post(words) }
  }

  private func choose(_ choice: LaunchChoice, _ together: TogetherModel, now: Date, calendar: Calendar) {
    let next = services.togetherPage(choice, mode: together.mode, at: now, calendar: calendar)
    together.choice = next.choice
    forgetPlace(together)
    Announcer.post("\(next.countLabel).")
  }

  private func forgetPlace(_ together: TogetherModel) {
    lastStill = nil
    together.placeToReturnTo = nil
  }

  private func press(_ video: Video, _ together: TogetherModel) {
    let answer = together.press(video.id)
    if answer == .full { nudges += 1 }
    Announcer.post(answer == .full ? TogetherWords.fullAnnouncement : countWords(together))
  }

  private func remove(_ video: Video, plan: TogetherPlan, _ together: TogetherModel) {
    let index = plan.chosen.firstIndex { $0.id == video.id } ?? 0
    together.press(video.id)
    Announcer.post(countWords(together))
    let target = TogetherModel.target(
      afterRemovingAt: index, remaining: together.choices.ids, hasPair: !plan.pair.isEmpty
    )
    Task {
      await Task.yield()
      switch target {
      case let .row(id): focused = TogetherLayout.rowID(id)
      case .start: focused = TogetherLayout.startID
      case .still: focused = lastStill
      }
    }
  }

  private func countWords(_ together: TogetherModel) -> String {
    TogetherWords.announcement(chosen: together.choices.ids.count)
  }

  private func askForMore(_ together: TogetherModel, plan: TogetherPlan) {
    nudges += 1
    Announcer.post(plan.line.isEmpty ? plan.heading : plan.line)
  }

  private func back(page: LaunchPage, isDimmed: Bool) {
    let destination = AllVideosBack.destination(
      focused: focused, groups: MonthGroups.groups(from: page.videos, calendar: .autoupdatingCurrent, byYear: page.groupsByYear),
      columns: TogetherLayout.columns(for: textSize), hasYearMenu: page.showsYearMenu && !isDimmed
    )
    guard destination == .top else { return model.leaveTogetherPage() }
    showHeader()
    lastStill = nil
    focused = LaunchMenus.yearID
  }

  private func moveToMenus(page: LaunchPage, live: [Video]) {
    guard !showsNotice(live), let last = LaunchMenus.shownIDs(on: page).last else { return }
    showHeader()
    focused = last
  }

  private func leaveEndedNotice(_ together: TogetherModel, still: String?) {
    guard noticeHasFocus, let still else { return }
    noticeHasFocus = false
    let place = lastMenu ?? together.placeToReturnTo ?? still
    Task {
      await Task.yield()
      focused = place
    }
  }

  private func showHeader() {
    withTransaction(Transaction(animation: nil)) { position.scrollTo(id: Self.headerID, anchor: .top) }
  }

  private func showsNotice(_ live: [Video]) -> Bool {
    !live.isEmpty && (words.isShowing || atTop || focused == AllVideosScreen.noticeID)
  }

  /// As wide as the page, so that Up from any menu reaches it.
  @ViewBuilder private func liveNotice(_ live: [Video]) -> some View {
    if showsNotice(live) {
      WatchLiveNotice(live: live, showsWords: words.isShowing, model: model)
        .focused($focused, equals: AllVideosScreen.noticeID)
        .padding(.top, 60)
        .padding(.trailing, StillRow.margin)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .focusSection()
    }
  }
}
