import AdAstraCore
import SwiftUI

struct AllVideosScreen: View {
  private static let headerID = "header"
  static let noticeID = LaunchMenus.idPrefix + "live"

  let model: AppModel

  @FocusState private var focused: String?
  @State private var position = ScrollPosition()
  @State private var stills = StillInFocus()
  @State private var cover = NoticeCover()
  /// Focus is on a still of the first row at the largest text, where the page comes to rest at its top.
  @State private var restsAtTop = false
  @State private var restedStill: String?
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
    let page = services.launchPage(model.launchChoice, at: now, calendar: calendar)
    let list = page.videos
    let isDimmed = TroubleRules.dimsStills(in: state)
    let live = services.offered(list.filter(\.isLive))
    let groups = MonthGroups.groups(from: list, calendar: calendar, byYear: page.groupsByYear)
    let target = isDimmed ? nil : stillToReturnTo(in: list)
    let returnMenu = lastMenu == Self.noticeID && live.isEmpty ? menuBeforeNotice : lastMenu
    let menus = isDimmed ? [] : LaunchMenus.shownIDs(on: page) + [LaunchMenus.searchID]
    let columns = AllVideosGrid.columnCount(for: textSize)
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        AllVideosHeader(
          page: page, described: lastMenu == nil ? list.first { $0.id == target } : nil,
          isUnderNotice: showsNotice(live) && (!atTop || textSize.isAccessibilitySize), isDimmed: isDimmed,
          notice: TroubleRules.notice(for: state, now: now),
          focus: $focused, choose: { choose($0, now: now, calendar: calendar) },
          onTryAgain: { await services.tryAgain() }, onSearch: { model.handle(.search) },
          onRightOfSearch: { if showsNotice(live) { focused = Self.noticeID } }
        )
        .id(Self.headerID)
        .zIndex(1)
        AllVideosGrid(
          groups: groups, isDimmed: isDimmed, now: now, calendar: calendar, places: services.savedPlaces,
          returnTarget: target, focus: $focused, onSelect: { model.openPage(of: $0) },
          arrows: StillArrows(ArrowTable.browseStill) { move, id, direction in
            switch move {
            case .liveNotice: moveToNotice(from: id, direction, groups: groups, live: live)
            case .stillBelow: if let below = MonthGroups.nearestBelow(id, in: groups, columns: columns) { focused = below }
            }
          },
          isCompact: true
        )
      }
      .padding(.horizontal, StillRow.margin)
      .padding(.bottom, 60)
    }
    .scrollPosition($position)
    .standsClear(of: cover, position: $position)
    .givesFocus(to: $stills, position: $position, focus: $focused)
    .defaultFocus(
      $focused, LaunchMenus.defaultFocus(lastMenu: returnMenu, shown: menus, still: target), priority: .userInitiated
    )
    .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < 1 } action: { _, new in
      atTop = new
    }
    .overlay(alignment: .topTrailing) { liveNotice(live, still: target) }
    .environment(\.noticeCover, cover)
    .background(Palette.nearBlack.ignoresSafeArea())
    .ignoresSafeArea()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("allVideosScreen")
    .onAppear(perform: takeReturnFocus)
    .remoteButtons(BrowseSituation(focused, in: groups, columns: columns, hasYearMenu: page.showsYearMenu, isDimmed: isDimmed)) { act in
      switch act {
      case .climbsToYearMenu: climb { focused = LaunchMenus.yearID }
      case .climbsToFirstStill: climb { stills.wanted = groups.first?.videos.first?.id }
      case .playsStill: if let video = list.first(where: { $0.id == focused }) { play(video) }
      }
    }
    .onChange(of: groups.map { $0.videos.map(\.id) }) { old, new in
      keepStillInFocus(from: old.flatMap(\.self), to: new.flatMap(\.self))
    }
    .onChange(of: isDimmed) { _, dimmed in
      if dimmed { position.scrollTo(edge: .top) }
    }
    .onChange(of: page.choice) { _, effective in
      if model.launchChoice != effective { model.launchChoice = effective }
    }
    .onScrollPhaseChange { _, phase, context in
      if phase == .idle { restAtTheTop(from: context.geometry) }
    }
    .onChange(of: focused) { _, new in
      guard let new else { return }
      restedStill = nil
      restsAtTop = textSize.isAccessibilitySize && StillPlace(new, in: groups, columns: columns) == .firstRow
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

  private func climb(then arrive: () -> Void) {
    showHeader()
    lastStill = nil
    arrive()
  }

  /// The lazy grid only estimates the height of what it has not drawn, so a jump to the top edge can stop above it.
  private func showHeader() {
    withTransaction(Transaction(animation: nil)) { position.scrollTo(id: Self.headerID, anchor: .top) }
  }

  /// A tall still of the first row scrolls the title off the screen, and is whole without that. Once per still, so that
  /// a return that falls short is not tried forever.
  private func restAtTheTop(from geometry: ScrollGeometry) {
    guard restsAtTop, restedStill != focused, geometry.contentOffset.y + geometry.contentInsets.top >= 1 else { return }
    restedStill = focused
    withAnimation(NoticeCover.ease) { position.scrollTo(id: Self.headerID, anchor: .top) }
  }

  /// A page about to come back to rest counts as at its top, so that the notice does not leave and return on the way.
  private func showsNotice(_ live: OfferedLive) -> Bool {
    !live.isEmpty && (words.isShowing || atTop || restsAtTop || focused == Self.noticeID)
  }

  /// The notice lies over the grid, where the focus engine finds a still behind it, or nothing at all.
  private func moveToNotice(from id: String, _ direction: MoveCommandDirection, groups: [MonthGroup], live: OfferedLive) {
    let columns = AllVideosGrid.columnCount(for: textSize)
    func isInLastColumn(_ id: String) -> Bool { MonthGroups.place(of: id, in: groups, columns: columns)?.column == columns - 1 }
    guard showsNotice(live), let place = MonthGroups.place(of: id, in: groups, columns: columns) else { return }
    let isUnderIt = !atTop && id == groups.lazy.flatMap(\.videos).map(\.id).first { stills.whole.contains($0) && isInLastColumn($0) }
    guard direction == .right ? place.isLast : isUnderIt else { return }
    stillBeforeNotice = id
    focused = Self.noticeID
  }

  /// As wide as the page, so that Up from any menu reaches it.
  @ViewBuilder private func liveNotice(_ live: OfferedLive, still: String?) -> some View {
    if showsNotice(live) {
      WatchLiveNotice(
        live: live, showsWords: words.isShowing, model: model, returnsTo: menuBeforeNotice ?? still, in: $focused
      )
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
