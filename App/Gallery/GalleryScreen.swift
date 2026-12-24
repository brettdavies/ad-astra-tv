import AdAstraCore
import SwiftUI

struct GalleryScreen: View {
  let model: AppModel
  let focus: GalleryFocus?

  @Environment(\.dynamicTypeSize) private var textSize
  @FocusState private var focused: GalleryFocus?
  @State private var shownID: String?
  @State private var clock = 0
  @State private var words: NoticeWords

  init(model: AppModel, focus: GalleryFocus?) {
    self.model = model
    self.focus = focus
    _words = State(
      initialValue: NoticeWords(time: model.services.time, holdsTimers: { AssistiveState.shared.holdsTimers })
    )
  }

  private static let bandGap: CGFloat = 16
  private static let bandRowSpacing: CGFloat = 24

  private var services: AppServices { model.services }

  private var now: Date {
    _ = clock
    return services.time.now
  }

  private var filters: Binding<VideoFilters> {
    Binding(get: { services.preferences.filters }, set: { services.preferences.filters = $0 })
  }

  var body: some View {
    let now = now
    let calendar = Calendar.autoupdatingCurrent
    let state = services.catalog.state
    let isDimmed = TroubleRules.dimsStills(in: state)
    let row = services.galleryRow(at: now)
    let live = isDimmed ? [] : row.filter(\.isLive)
    let cards = GalleryCards.shown(
      hasStills: !row.isEmpty, isDimmed: isDimmed, offersTogether: services.offersTogether,
      offersLanding: services.offersLanding
    )
    let start = startTarget(in: row, cards: cards)
    let startID = start.flatMap(Self.videoID)
    let hero = row.first { $0.id == (shownID ?? startID) } ?? row.first
    let notice = TroubleRules.notice(for: state, filters: services.preferences.filters, now: now)
    ZStack(alignment: .topLeading) {
      GalleryBackdrop(video: hero)
        .grayscale(isDimmed ? 1 : 0)
        .colorMultiply(isDimmed ? Color(white: 0.45) : .white)
      if let notice, notice.button == nil {
        TroubleNoticeView(notice: notice, isCentered: true)
          .padding(.horizontal, StillRow.margin)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      GalleryCardPage(cards: cards, focus: $focused, start: start, onOpen: { model.handle($0.action) }, upper: {
        VStack(alignment: .leading, spacing: 0) {
          topBand(live: live, hero: hero, isDimmed: isDimmed)
          heroSlot(hero, notice: notice, isDimmed: isDimmed, now: now, calendar: calendar)
            .padding(.top, GalleryCardLayout.gapBelowBand(textSize))
            .padding(.bottom, GalleryCardLayout.gapAboveRow(textSize))
          StillRow(
            items: row.map { video in
              StillRowItem(
                video: video, placeSeconds: services.savedPlaces.place(for: video.id), now: now, calendar: calendar
              )
            },
            focus: $focused,
            start: start,
            isDimmed: isDimmed,
            onSelect: { model.handle(.watch($0, WatchOptions())) }
          )
          .frame(minHeight: textSize.isAccessibilitySize ? nil : GalleryCardLayout.rowHeight, alignment: .top)
        }
      })
    }
    .ignoresSafeArea()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("gallery")
    .onChange(of: focused) { _, new in
      if let id = Self.videoID(new) { shownID = id }
    }
    .onChange(of: isDimmed) { _, dimmed in
      if !dimmed { focused = Self.refocus(on: shownID, in: row, fallback: start) }
    }
    .feedsLiveNotice(words, services: services, hasLive: !live.isEmpty, arrivedFromTrouble: model.arrivedFromTrouble)
    .movesWithTime(services: services, clock: $clock)
    .task { await focusRequestedButton() }
  }

  private func topBand(live: [Video], hero: Video?, isDimmed: Bool) -> some View {
    Group {
      if !isDimmed { band(live: live, hero: hero) }
    }
    .frame(minHeight: GlassMetrics.buttonHeight, alignment: .top)
    .padding(.horizontal, StillRow.margin)
    .focusSection()
  }

  @ViewBuilder
  private func band(live: [Video], hero: Video?) -> some View {
    if let newest = live.first {
      row(hero) {
        LiveNotice(name: newest.shortTitle ?? newest.title, showsWords: words.isShowing) {
          if let request = AppRequest.watchLive(live) { model.handle(request) }
        }
      }
    } else if let text = model.nextLaunchText, let id = model.nextLaunch.launchID {
      ViewThatFits(in: .horizontal) {
        row(hero) { nextLaunch(text, id: id, isCapped: true) }
        VStack(alignment: .leading, spacing: GalleryScreen.bandRowSpacing) {
          filterBar(hero)
          nextLaunch(text, id: id, isCapped: false).frame(maxWidth: .infinity, alignment: .trailing)
        }
      }
    } else {
      filterBar(hero)
    }
  }

  private func row(_ hero: Video?, @ViewBuilder trailing: () -> some View) -> some View {
    HStack(alignment: .top, spacing: 0) {
      filterBar(hero)
      Spacer(minLength: GalleryScreen.bandGap)
      trailing()
    }
  }

  private func filterBar(_ hero: Video?) -> some View {
    FilterBar(
      filters: filters, onMultiview: hero.map { video in { model.handle(.multiview(.with(video))) } },
      onSettings: { model.handle(.settings) }, focus: $focused
    )
  }

  private func nextLaunch(_ text: String, id: String, isCapped: Bool) -> some View {
    NextLaunchButton(text: text, isCapped: isCapped) { model.handle(.countdown(launchID: id)) }
      .focused($focused, equals: .nextLaunch)
  }

  private func heroSlot(
    _ hero: Video?, notice: TroubleNotice?, isDimmed: Bool, now: Date, calendar: Calendar
  ) -> some View {
    Group {
      if let notice {
        if notice.button == nil {
          Color.clear
        } else {
          TroubleNoticeView(
            notice: notice, size: isDimmed ? .hero : .message, wantsFocus: notice.button == .tryAgain,
            onButton: { services.perform($0) }
          )
        }
      } else if let hero {
        GalleryHero(
          title: hero.title,
          facts: GalleryRules.facts(
            for: hero, placeSeconds: services.savedPlaces.place(for: hero.id), now: now, calendar: calendar
          ),
          isLive: hero.isLive,
          guestLine: services.preferences.videoDescriptions && !hero.description.isEmpty ? hero.description : nil
        )
      } else {
        Color.clear
      }
    }
    .padding(.horizontal, StillRow.margin)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
  }

  private func startTarget(in row: [Video], cards: [GalleryCard]) -> GalleryFocus? {
    if case let .video(id)? = focus, row.contains(where: { $0.id == id }) { return focus }
    if let focus, cards.contains(where: { $0.focus == focus }) { return focus }
    return row.first.map { .video($0.id) }
  }

  static func refocus(on last: String?, in row: [Video], fallback: GalleryFocus?) -> GalleryFocus? {
    guard let last, row.contains(where: { $0.id == last }) else { return fallback }
    return .video(last)
  }

  private static func videoID(_ target: GalleryFocus?) -> String? {
    if case let .video(id)? = target { id } else { nil }
  }

  private func focusRequestedButton() async {
    let row = services.galleryRow(at: now)
    let hasLive = row.contains(where: \.isLive)
    let cards = GalleryCards.shown(
      hasStills: !row.isEmpty, isDimmed: TroubleRules.dimsStills(in: services.catalog.state),
      offersTogether: services.offersTogether, offersLanding: services.offersLanding
    )
    switch focus {
    case .nextLaunch where model.nextLaunchText != nil && !hasLive: await Task.yield(); focused = .nextLaunch
    case .settings: await Task.yield(); focused = .settings
    case let target? where cards.contains(where: { $0.focus == target }): await Task.yield(); focused = target
    default: break
    }
  }
}
