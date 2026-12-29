import AdAstraCore
import SwiftUI

struct AllVideosScreen: View {
  private static let headerID = "header"
  static let noticeID = LaunchMenus.idPrefix + "live"

  let model: AppModel

  @FocusState private var focused: String?
  @State private var position = ScrollPosition()
  @State private var stills = StillInFocus()
  @State private var lastStill: String?
  @State private var stillBeforeNotice: String?
  @State private var lastMenu: String?
  @State private var menuBeforeNotice: String?
  @State private var atTop = true
  @State private var clock = 0
  @State private var words: NoticeWords
  @Environment(\.dynamicTypeSize) private var textSize

  init(model: AppModel) {
    self.model = model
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
    let filters = services.preferences.filters
    let page = services.launchPage(model.launchChoice, at: now, calendar: calendar)
    let list = page.videos
    let isDimmed = TroubleRules.dimsStills(in: state)
    let live = isDimmed ? [] : list.filter(\.isLive)
    let groups = MonthGroups.groups(from: list, calendar: calendar, byYear: page.groupsByYear)
    let target = isDimmed ? nil : stillToReturnTo(in: list)
    let returnMenu = lastMenu == Self.noticeID && live.isEmpty ? menuBeforeNotice : lastMenu
    let menus = isDimmed ? [] : LaunchMenus.shownIDs(on: page) + [LaunchMenus.searchID]
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        AllVideosHeader(
          page: page, described: lastMenu == nil ? list.first { $0.id == target } : nil,
          isUnderNotice: showsNotice(live) && (!atTop || textSize.isAccessibilitySize), isDimmed: isDimmed,
          notice: TroubleRules.notice(for: state, filters: filters, now: now),
          focus: $focused, choose: { choose($0, now: now, calendar: calendar) },
          chooseVideos: { choose(videos: $0, from: page.choice, now: now, calendar: calendar) },
          onNoticeButton: { await services.perform($0) }, onSearch: { model.handle(.search) },
          onRightOfSearch: { if showsNotice(live) { focused = Self.noticeID } }
        )
        .id(Self.headerID)
        .zIndex(1)
        AllVideosGrid(
          groups: groups, isDimmed: isDimmed, now: now, calendar: calendar, places: services.savedPlaces,
          returnTarget: target, focus: $focused, onSelect: { model.openPage(of: $0) },
          onMove: { moveToNotice(from: $0, $1, groups: groups, live: live) }, isCompact: true
        )
      }
      .padding(.horizontal, StillRow.margin)
      .padding(.bottom, 60)
    }
    .scrollPosition($position)
    .givesFocus(to: $stills, position: $position, focus: $focused)
    .defaultFocus(
      $focused, LaunchMenus.defaultFocus(lastMenu: returnMenu, shown: menus, still: target), priority: .userInitiated
    )
    .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < 1 } action: { _, new in
      atTop = new
    }
    .overlay(alignment: .topTrailing) { liveNotice(live, still: target) }
    .background(Palette.nearBlack.ignoresSafeArea())
    .ignoresSafeArea()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("allVideosScreen")
    .onAppear(perform: takeReturnFocus)
    .onExitCommand(perform: climb(groups: groups, hasYearMenu: page.showsYearMenu && !isDimmed))
    .onPlayPauseCommand { if let id = focused, let video = list.first(where: { $0.id == id }) { play(video) } }
    .onChange(of: groups.map { $0.videos.map(\.id) }) { old, new in
      keepStillInFocus(from: old.flatMap(\.self), to: new.flatMap(\.self))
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
        if new != Self.noticeID { menuBeforeNotice = new }
        if new == Self.noticeID, let left = stillBeforeNotice {
          // The focus engine can pass over another still on its way to the notice.
          lastStill = left
          stillBeforeNotice = nil
        }
      } else {
        lastStill = new
        lastMenu = nil
        menuBeforeNotice = nil
      }
    }
    .feedsLiveNotice(words, services: services, hasLive: !live.isEmpty)
    .movesWithTime(services: services, clock: $clock)
  }

  private func stillToReturnTo(in list: [Video]) -> String? {
    lastStill.flatMap { id in list.contains { $0.id == id } ? id : nil } ?? list.first?.id
  }

  private func keepStillInFocus(from old: [String], to new: [String]) {
    guard let held = focused, let index = old.firstIndex(of: held), !new.isEmpty else { return }
    stills.wanted = new.contains(held) ? held : new[min(index, new.count - 1)]
  }

  private func choose(_ choice: LaunchChoice, now: Date, calendar: Calendar) {
    let next = services.launchPage(choice, at: now, calendar: calendar)
    model.launchChoice = next.choice
    lastStill = nil
    Announcer.post(next.countLine)
  }

  private func choose(videos kinds: VideoFilters, from choice: LaunchChoice, now: Date, calendar: Calendar) {
    services.preferences.filters = kinds
    choose(choice.showing(kinds), now: now, calendar: calendar)
  }

  /// The way to the top of the page, while the still in focus is below the first row.
  private func climb(groups: [MonthGroup], hasYearMenu: Bool) -> (() -> Void)? {
    let destination = AllVideosBack.destination(
      focused: focused, groups: groups, columns: AllVideosGrid.columnCount(for: textSize), hasYearMenu: hasYearMenu
    )
    guard destination == .top else { return nil }
    return {
      showHeader()
      lastStill = nil
      focused = LaunchMenus.yearID
    }
  }

  /// The lazy grid only estimates the height of what it has not drawn, so a jump to the top edge can stop above it.
  private func showHeader() {
    withTransaction(Transaction(animation: nil)) { position.scrollTo(id: Self.headerID, anchor: .top) }
  }

  private func showsNotice(_ live: [Video]) -> Bool { !live.isEmpty && (words.isShowing || atTop || focused == Self.noticeID) }

  /// The notice lies over the grid, where the focus engine finds a still behind it, or nothing at all.
  private func moveToNotice(from id: String, _ direction: MoveCommandDirection, groups: [MonthGroup], live: [Video]) {
    let columns = AllVideosGrid.columnCount(for: textSize)
    func isInLastColumn(_ id: String) -> Bool { MonthGroups.place(of: id, in: groups, columns: columns)?.column == columns - 1 }
    guard showsNotice(live), let place = MonthGroups.place(of: id, in: groups, columns: columns) else { return }
    let isUnderIt = !atTop && id == groups.lazy.flatMap(\.videos).map(\.id).first { stills.whole.contains($0) && isInLastColumn($0) }
    guard direction == .right ? place.isLast : direction == .up && isUnderIt else { return }
    stillBeforeNotice = id
    focused = Self.noticeID
  }

  /// As wide as the page, so that Up from any menu reaches it.
  @ViewBuilder private func liveNotice(_ live: [Video], still: String?) -> some View {
    if showsNotice(live) {
      WatchLiveNotice(live: live, showsWords: words.isShowing, model: model) { stills.wanted = still }
        .focused($focused, equals: Self.noticeID)
        .padding(.top, 60)
        .padding(.trailing, StillRow.margin)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .focusSection()
    }
  }

  /// The stack gives focus back to the still that had it. Another video can have played since, and a page that a link
  /// opens gets focus near where it was before.
  private func takeReturnFocus() {
    let page = services.launchPage(model.launchChoice, at: now, calendar: .autoupdatingCurrent)
    if lastStill == nil, lastMenu == nil { focused = page.videos.first?.id }
    guard case let .video(id) = model.returnFocus else { return }
    model.returnFocus = nil
    guard id != lastStill, page.videos.contains(where: { $0.id == id }) else { return }
    lastStill = id
    position.scrollTo(id: id, anchor: .center)
    stills.wanted = id
  }

  private func play(_ video: Video) {
    model.handle(.watch(video, WatchOptions()))
  }
}
