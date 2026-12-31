import AdAstraCore
import SwiftUI

/// The Gallery and the stack of pages that open from it.
struct GalleryScreen: View {
  let model: AppModel

  @Environment(\.dynamicTypeSize) private var textSize
  @FocusState private var focused: GalleryFocus?
  @State private var shownID: String?
  @State private var lastFocus: GalleryFocus?
  @State private var rowResets = 0
  @State private var clock = 0
  @State private var textFrame = CGRect.zero
  private let assistive = AssistiveState.shared

  private var services: AppServices { model.services }

  /// What the way here named for focus.
  private var wanted: GalleryFocus? { model.path.isEmpty ? model.returnFocus : nil }

  private var now: Date {
    _ = clock
    return services.time.now
  }

  var body: some View {
    let now = now
    let calendar = Calendar.autoupdatingCurrent
    let state = services.catalog.state
    let isDimmed = TroubleRules.dimsStills(in: state)
    let row = services.galleryRow(at: now)
    let live = row.filter(\.isLive)
    let cards = GalleryCards.shown(
      hasStills: !row.isEmpty, isDimmed: isDimmed, offersTogether: services.offersTogether,
      offersLanding: services.offersLanding
    )
    let start = startTarget(in: row, cards: cards)
    let target = focusTarget(in: row, start: start)
    let startID = start.flatMap(Self.videoID)
    let hero = row.first { $0.id == (shownID ?? startID) } ?? row.first
    let notice = TroubleRules.notice(for: state, now: now)
    let isEmptyLibrary = notice?.offersTryAgain == true && !isDimmed
    let onCard = textSize.isAccessibilitySize && cards.contains { $0.focus == focused }
    let situation = situation(in: row, isDimmed: isDimmed)
    let onStill = Self.videoID(focused) != nil
    NavigationStack(path: Binding { model.path } set: { model.stackChanged(to: $0) }) {
      ZStack(alignment: .topLeading) {
        GalleryBackdrop(video: hero, textFrame: textFrame)
          .grayscale(isDimmed ? 1 : 0)
          .colorMultiply(isDimmed ? Color(white: 0.45) : .white)
        Palette.nearBlack
          .opacity(onCard ? GalleryCardLayout.cardsShade : 0)
          .ignoresSafeArea()
          .allowsHitTesting(false)
          .accessibilityHidden(true)
        GalleryCardPage(cards: cards, focus: $focused, start: start, onOpen: { model.handle($0.action) }, upper: {
          VStack(alignment: .leading, spacing: 0) {
            topLine(live: live, hero: hero, isDimmed: isDimmed)
            heroSlot(hero, notice: isEmptyLibrary ? nil : notice, isDimmed: isDimmed, now: now, calendar: calendar)
              .opacity(onCard ? 0 : 1)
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
              resets: rowResets,
              situation: onStill ? situation : nil,
              onPlayPause: { model.handle(.watch($0, WatchOptions())) },
              onSelect: { model.openPage(of: $0) }
            )
            .frame(minHeight: textSize.isAccessibilitySize ? nil : GalleryCardLayout.rowHeight, alignment: .top)
          }
        })
        if let notice, isEmptyLibrary {
          TroubleNoticeView(notice: notice, wantsFocus: true, isCentered: true, onTryAgain: { await services.tryAgain() })
            .padding(.horizontal, StillRow.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      }
      .ignoresSafeArea()
      .animation(assistive.reduceMotion ? nil : .easeInOut(duration: 0.3), value: onCard)
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("gallery")
      .remoteButtons(onStill ? nil : situation) { act in
        switch act {
        case .climbsToFirstStill: if let first = row.first { focused = .video(first.id) }
        case .playsStill:
          if let video = row.first(where: { .video($0.id) == focused }) { model.handle(.watch(video, WatchOptions())) }
        }
      }
      .onAppear { takeFocus(in: row, cards: cards) }
      .onChange(of: wanted) { _, new in if new != nil { takeFocus(in: row, cards: cards) } }
      .onChange(of: focused) { _, new in
        guard model.path.isEmpty else { return }
        if let id = Self.videoID(new) { shownID = id }
        if let new { lastFocus = new }
      }
      .onChange(of: isDimmed) { _, dimmed in
        if !dimmed, model.path.isEmpty { focused = Self.refocus(on: shownID, in: row, fallback: start) }
      }
      .announcesGoingLive(services: services)
      .movesWithTime(services: services, clock: $clock)
      .navigationDestination(for: Page.self) { PageScreen(model: model, screen: $0.screen).id($0) }
    }
    // A Back while nothing has focus leaves the app, so focus can't wait for the page to appear. The stack hosts each page
    // in a view of its own, and a focus update for the whole window doesn't look for a default in there.
    .defaultFocus($focused, model.path.isEmpty ? target : nil, priority: .userInitiated)
  }

  private func topLine(live: [Video], hero: Video?, isDimmed: Bool) -> some View {
    Group {
      if !isDimmed {
        GalleryTopLine(
          wanted: model.topLine(live: live, nextLaunch: nextLaunch, hasVideos: hero != nil),
          focus: $focused,
          onNextLaunch: { model.handle(.countdown(launchID: $0)) },
          onWatchLive: { if let request = AppRequest.watchLive(services.offered(live)) { model.handle(request) } },
          onMultiview: { if let hero { model.handle(.multiview(.with(hero))) } },
          onSearch: { model.handle(.search) },
          onSettings: { model.handle(.settings) }
        )
      }
    }
    .frame(minHeight: GlassMetrics.buttonHeight, alignment: .top)
    .padding(.horizontal, StillRow.margin)
  }

  private var nextLaunch: TopLineContent.First? {
    guard let text = model.nextLaunchText, let id = model.nextLaunch.launchID else { return nil }
    let short = model.nextLaunch.buttonText(
      now: now, calendar: .autoupdatingCurrent, words: services.launchWords(for: id), isShort: true,
      largestText: textSize.isAccessibilitySize
    )
    return .nextLaunch(launchID: id, text: text, short: short ?? text)
  }

  private func heroSlot(
    _ hero: Video?, notice: TroubleNotice?, isDimmed: Bool, now: Date, calendar: Calendar
  ) -> some View {
    Group {
      if let notice {
        TroubleNoticeView(
          notice: notice, size: isDimmed ? .hero : .message, wantsFocus: notice.offersTryAgain,
          onTryAgain: { await services.tryAgain() }
        )
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(GalleryCardLayout.page)) } action: { textFrame = $0 }
      } else if let hero {
        GalleryHero(
          title: hero.title,
          facts: GalleryRules.facts(
            for: hero, placeSeconds: services.savedPlaces.place(for: hero.id), now: now, calendar: calendar
          ),
          isLive: hero.isLive,
          guestLine: hero.description.isEmpty ? nil : hero.description,
          onTextFrame: { textFrame = $0 }
        )
      } else {
        Color.clear
      }
    }
    .padding(.horizontal, StillRow.margin)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
  }

  private func startTarget(in row: [Video], cards: [GalleryCard]) -> GalleryFocus? {
    if case let .video(id)? = wanted, row.contains(where: { $0.id == id }) { return wanted }
    if let wanted, cards.contains(where: { $0.focus == wanted }) { return wanted }
    return Self.refocus(on: shownID, in: row, fallback: row.first.map { .video($0.id) })
  }

  static func refocus(on last: String?, in row: [Video], fallback: GalleryFocus?) -> GalleryFocus? {
    guard let last, row.contains(where: { $0.id == last }) else { return fallback }
    return .video(last)
  }

  /// Where the focus is, for the remote. The row answers for its stills, and this page for its cards and buttons.
  private func situation(in row: [Video], isDimmed: Bool) -> GallerySituation? {
    guard let focused else { return nil }
    if Self.videoID(focused) != nil { return focused == row.first.map { .video($0.id) } ? .firstStill : .still }
    return isDimmed || row.isEmpty ? .nothingToPlay : .control
  }

  private static func videoID(_ target: GalleryFocus?) -> String? {
    if case let .video(id)? = target { id } else { nil }
  }

  /// The stack gives focus back to what had it. A link or a video can lead to something else.
  private func takeFocus(in row: [Video], cards: [GalleryCard]) {
    guard model.path.isEmpty else { return }
    let left = wanted ?? lastFocus
    // A page opened from the top line leads back to the still that showed, unless something is live.
    let keepsStill = [.settings, .nextLaunch, .search].contains(left) && row.first?.isLive == false
    shownID = Self.videoID(left) ?? (keepsStill ? shownID : nil)
    if wanted != nil {
      let target = focusTarget(in: row, start: startTarget(in: row, cards: cards))
      if let id = Self.videoID(target) { shownID = id }
      model.returnFocus = nil
      focused = target
    }
    if left != nil, shownID == nil { rowResets += 1 }
  }

  private func focusTarget(in row: [Video], start: GalleryFocus?) -> GalleryFocus? {
    if wanted == .nextLaunch, model.nextLaunchText != nil, !row.contains(where: \.isLive) { wanted } else { start }
  }
}
