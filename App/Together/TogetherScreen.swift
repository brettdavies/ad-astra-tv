import AdAstraCore
import SwiftUI

struct TogetherScreen: View {
  private static let headerID = "header"

  let model: AppModel
  let together: TogetherModel

  @FocusState private var focused: String?
  @State private var position = ScrollPosition()
  @State private var lastStill: String?
  @State private var lastMenu: String?
  @State private var atTop = true
  @State private var nudges = 0
  @State private var noticeHasFocus = false
  @State private var clock = 0
  @State private var words: NoticeWords
  @State private var lastPlace: String?
  @State private var stills = StillInFocus()
  @State private var cover = NoticeCover()
  @State private var rest = TopRest()
  @Environment(\.dynamicTypeSize) private var textSize

  init(model: AppModel, together: TogetherModel) {
    self.model = model
    self.together = together
    _words = State(initialValue: NoticeWords(time: model.services.time))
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
    let isDimmed = TroubleRules.dimsStills(in: state)
    let page = services.togetherPage(together.choice, mode: together.mode, at: now, calendar: calendar)
    let plan = together.plan(on: page, in: state.catalog, isDimmed: isDimmed)
    let live = services.offeredLive(at: now)
    let still = isDimmed ? nil : stillToReturnTo(on: page)
    let listTarget = plan.canStart ? TogetherLayout.startID : plan.chosen.first.map { TogetherLayout.rowID($0.id) }
    let syncKey = plan.start.map(\.id) + [String(state.catalog?.generatedAt.timeIntervalSince1970 ?? 0)]
    return HStack(alignment: .top, spacing: 0) {
      pictures(page: page, isDimmed: isDimmed, still: still)
      TogetherList(
        plan: plan, removedLine: together.removedLine, apartLine: model.togetherApartLine, nudges: nudges,
        focus: $focused, defaultTarget: listTarget,
        top: TogetherLayout.listTop(for: textSize, hasNotice: !live.isEmpty),
        onRemove: { remove($0, plan: plan) }, onStart: { model.startTogether() },
        onUpFromTop: { moveToMenus(page: page, live: live) }
      )
    }
    .overlay(alignment: .topTrailing) { liveNotice(live, still: still) }
    .environment(\.noticeCover, cover)
    .onChange(of: live.isEmpty) { leaveEndedNotice(live: live, still: still) }
    .background(Palette.nearBlack.ignoresSafeArea())
    .ignoresSafeArea()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("togetherScreen")
    .onAppear {
      if together.choosesFocus { startAtTheTop() }
      leaveEndedNotice(live: live, still: still)
    }
    .remoteButtons(situation(of: focused, on: page, isDimmed: isDimmed)) { act in
      switch act {
      case .climbsToYearMenu: climb { focused = LaunchMenus.yearID }
      case .climbsToFirstStill: climb { stills.wanted = groups(on: page).first?.videos.first?.id }
      case .starts: if plan.canStart || isDimmed { model.startTogether() } else { askForMore(plan: plan) }
      }
    }
    .onChange(of: isDimmed) { _, dimmed in
      if dimmed { position.scrollTo(edge: .top) }
    }
    .onChange(of: page.choice) { _, effective in
      if together.choice != effective { together.choice = effective }
    }
    .onChange(of: focused) { _, new in
      guard let new else { return }
      remember(new)
      let place = StillPlace(new, in: groups(on: page), columns: TogetherLayout.columns(for: textSize))
      rest.focusMoved(toTallFirstRow: textSize.isAccessibilitySize && place == .firstRow)
    }
    .onChange(of: syncKey, initial: true) { model.syncTogetherFiles() }
    .task { await takeFirstFocus(plan: plan, page: page, still: isDimmed ? nil : page.videos.first?.id, listTarget: listTarget) }
    .feedsLiveNotice(words, services: services, hasLive: !live.isEmpty)
    .movesWithTime(services: services, clock: $clock)
  }

  private func remember(_ new: String) {
    noticeHasFocus = new == AllVideosScreen.noticeID
    if noticeHasFocus { return }
    if new.hasPrefix(LaunchMenus.idPrefix) {
      lastMenu = new
    } else {
      lastMenu = nil
      lastPlace = new
      if !TogetherLayout.isList(new) { lastStill = new }
    }
  }

  private func startAtTheTop() {
    forgetPlace()
    lastMenu = nil
    showHeader()
  }

  private func takeFirstFocus(
    plan: TogetherPlan, page: LaunchPage, still: String?, listTarget: String?
  ) async {
    guard together.choosesFocus else { return }
    together.choosesFocus = false
    await Task.yield()
    let startsInList = together.hasStarted || (plan.canStart && !plan.chosen.isEmpty)
    focused = startsInList ? listTarget ?? still : still
    // Focus on a picture scrolls the large header away, once the focus has moved.
    try? await Task.sleep(for: .milliseconds(100))
    if let focused, !TogetherLayout.isList(focused), focused == page.videos.first?.id { showHeader() }
  }

  private func pictures(page: LaunchPage, isDimmed: Bool, still: String?) -> some View {
    let now = now
    let calendar = Calendar.autoupdatingCurrent
    let menus = isDimmed ? [] : LaunchMenus.shownIDs(on: page)
    let chosen = together.choices.ids
    let groups = groups(on: page)
    let columns = TogetherLayout.columns(for: textSize)
    let arrows = StillArrows(ArrowTable.togetherStill) { move, id, _ in
      switch move {
      case .stillBelow: if let below = MonthGroups.nearestBelow(id, in: groups, columns: columns) { focused = below }
      }
    }
    return ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        TogetherHeader(
          page: page, isDimmed: isDimmed,
          notice: TroubleRules.notice(for: services.catalog.state, now: now),
          focus: $focused, choose: { choose($0, now: now, calendar: calendar) },
          chooseKind: { choose(kind: $0) }, onTryAgain: { await services.tryAgain() }
        )
        .id(Self.headerID)
        AllVideosGrid(
          groups: groups,
          isDimmed: isDimmed, now: now, calendar: calendar, places: nil, returnTarget: still,
          focus: $focused, onSelect: { press($0) },
          columnCount: columns,
          chosenPosition: { id in chosen.firstIndex(of: id).map { $0 + 1 } },
          fadesUnchosen: chosen.count >= TogetherChoices.limit,
          landing: landingNamer(kind: page.kind), arrows: arrows
        )
        .id(page.kind)
      }
      .padding(.leading, StillRow.margin)
      .padding(.bottom, 60)
    }
    .frame(width: TogetherLayout.listX(for: textSize))
    .scrollPosition($position)
    .standsClear(of: cover, position: $position)
    .restsAtTheTop($rest, on: Self.headerID, position: $position)
    .givesFocus(to: $stills, position: $position, focus: $focused)
    .defaultFocus(
      $focused, LaunchMenus.defaultFocus(lastMenu: lastMenu, shown: menus, still: still), priority: .userInitiated
    )
    .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < 1 } action: { _, new in
      atTop = new
    }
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

  private func choose(kind: LandingKind) {
    together.change(to: kind, in: services.catalog.state.catalog)
    forgetPlace()
    if let words = together.removedLine { Announcer.post(words) }
  }

  private func choose(_ choice: LaunchChoice, now: Date, calendar: Calendar) {
    let next = services.togetherPage(choice, mode: together.mode, at: now, calendar: calendar)
    together.choice = next.choice
    forgetPlace()
    Announcer.post("\(next.countLabel).")
  }

  private func forgetPlace() {
    lastStill = nil
    lastPlace = nil
  }

  private func press(_ video: Video) {
    let answer = together.press(video.id)
    if answer == .full { nudges += 1 }
    Announcer.post(answer == .full ? TogetherWords.fullAnnouncement : countWords())
  }

  private func remove(_ video: Video, plan: TogetherPlan) {
    let index = plan.chosen.firstIndex { $0.id == video.id } ?? 0
    together.press(video.id)
    Announcer.post(countWords())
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

  private func countWords() -> String {
    TogetherWords.announcement(chosen: together.choices.ids.count)
  }

  private func askForMore(plan: TogetherPlan) {
    nudges += 1
    Announcer.post(plan.line.isEmpty ? plan.heading : plan.line)
  }

  private func moveToMenus(page: LaunchPage, live: OfferedLive) {
    guard !showsNotice(live), let last = LaunchMenus.shownIDs(on: page).last else { return }
    showHeader()
    focused = last
  }

  /// A livestream can end while another page covers this one.
  private func leaveEndedNotice(live: OfferedLive, still: String?) {
    guard live.isEmpty, noticeHasFocus, model.screen.isTogetherPage, let still else { return }
    noticeHasFocus = false
    let place = lastMenu ?? lastPlace ?? still
    Task {
      await Task.yield()
      focused = place
    }
  }

  private func showHeader() {
    withTransaction(Transaction(animation: nil)) { position.scrollTo(id: Self.headerID, anchor: .top) }
  }

  private func showsNotice(_ live: OfferedLive) -> Bool {
    !live.isEmpty && (words.isShowing || atTop || rest.holds || focused == AllVideosScreen.noticeID)
  }

  /// As wide as the page, so that Up from any menu reaches it.
  @ViewBuilder private func liveNotice(_ live: OfferedLive, still: String?) -> some View {
    if showsNotice(live) {
      WatchLiveNotice(
        live: live, showsWords: words.isShowing, model: model, returnsTo: lastMenu ?? lastPlace ?? still, in: $focused
      )
      .focused($focused, equals: AllVideosScreen.noticeID)
      .padding(.top, 60)
      .padding(.trailing, StillRow.margin)
      .frame(maxWidth: .infinity, alignment: .trailing)
      .focusSection()
    }
  }
}

private extension TogetherScreen {
  func groups(on page: LaunchPage) -> [MonthGroup] {
    MonthGroups.groups(from: page.videos, calendar: .autoupdatingCurrent, byYear: page.groupsByYear)
  }

  /// Where `focused` is, for the remote.
  func situation(of focused: String?, on page: LaunchPage, isDimmed: Bool) -> TogetherSituation {
    TogetherSituation(
      focused, in: groups(on: page), columns: TogetherLayout.columns(for: textSize), hasYearMenu: page.showsYearMenu, isDimmed: isDimmed
    )
  }

  func climb(then arrive: () -> Void) {
    showHeader()
    lastStill = nil
    arrive()
  }
}
