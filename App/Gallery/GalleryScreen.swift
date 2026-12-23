import AdAstraCore
import Combine
import SwiftUI

struct GalleryScreen: View {
  let model: AppModel
  let focus: GalleryFocus?

  @Environment(\.dynamicTypeSize) private var textSize
  @FocusState private var focused: GalleryFocus?
  @State private var shownID: String?
  @State private var clock = 0
  @State private var words: NoticeWords

  private static let viewerClockChanges = Publishers.MergeMany([
    NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange),
    NotificationCenter.default.publisher(for: .NSCalendarDayChanged),
    NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification),
  ])

  init(model: AppModel, focus: GalleryFocus?) {
    self.model = model
    self.focus = focus
    _words = State(
      initialValue: NoticeWords(time: model.services.time, holdsTimers: { AssistiveState.shared.holdsTimers })
    )
  }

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
    let row = row(at: now)
    let live = row.filter(\.isLive)
    let startID = startTarget(in: row).flatMap(Self.videoID)
    let hero = row.first { $0.id == (shownID ?? startID) } ?? row.first
    ZStack(alignment: .topLeading) {
      GalleryBackdrop(video: hero)
      VStack(alignment: .leading, spacing: textSize.isAccessibilitySize ? 24 : 60) {
        topBand(live: live, hero: hero)
        heroText(hero, now: now, calendar: calendar)
        StillRow(
          items: row.map { video in
            StillRowItem(
              video: video, placeSeconds: services.savedPlaces.place(for: video.id), now: now, calendar: calendar
            )
          },
          focus: $focused,
          start: startTarget(in: row),
          onSelect: { model.handle(.watch($0, WatchOptions())) }
        )
      }
      .padding(.vertical, 60)
    }
    .ignoresSafeArea()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("gallery")
    .onChange(of: focused) { _, new in
      if let id = Self.videoID(new) { shownID = id }
    }
    .onChange(of: live.isEmpty) { _, none in
      if none { words.hide() }
    }
    .onReceive(Self.viewerClockChanges.receive(on: DispatchQueue.main)) { _ in clock += 1 }
    .task { await announceGoingLive() }
    .task { await focusRequestedButton() }
    .task(id: services.catalog.state.catalog?.generatedAt) { await keepTimeMoving() }
  }

  private func topBand(live: [Video], hero: Video?) -> some View {
    HStack(alignment: .top, spacing: 40) {
      FilterBar(
        filters: filters, onMultiview: hero.map { video in { model.handle(.multiview(.with(video))) } },
        onSettings: { model.handle(.settings) }, focus: $focused
      )
      Spacer(minLength: 0)
      if let newest = live.first {
        LiveNotice(name: newest.shortTitle ?? newest.title, showsWords: words.isShowing) {
          if let request = AppRequest.watchLive(live) { model.handle(request) }
        }
      } else if let text = model.nextLaunchText, let id = model.nextLaunch.launchID {
        NextLaunchButton(text: text) { model.handle(.countdown(launchID: id)) }
          .focused($focused, equals: .nextLaunch)
      }
    }
    .padding(.horizontal, StillRow.margin)
    .focusSection()
  }

  private func heroText(_ hero: Video?, now: Date, calendar: Calendar) -> some View {
    Group {
      if let hero {
        GalleryHero(
          title: hero.title,
          facts: GalleryRules.facts(
            for: hero, placeSeconds: services.savedPlaces.place(for: hero.id), now: now, calendar: calendar
          ),
          isLive: hero.isLive,
          guestLine: services.preferences.videoDescriptions && !hero.description.isEmpty ? hero.description : nil
        )
        .padding(.horizontal, StillRow.margin)
      } else {
        Color.clear
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
  }

  private func row(at now: Date) -> [Video] {
    guard let catalog = services.catalog.state.catalog else { return [] }
    return GalleryRules.row(in: catalog, filters: services.preferences.filters, now: now)
  }

  private func startTarget(in row: [Video]) -> GalleryFocus? {
    if case let .video(id)? = focus, row.contains(where: { $0.id == id }) { return focus }
    return row.first.map { .video($0.id) }
  }

  private static func videoID(_ target: GalleryFocus?) -> String? {
    if case let .video(id)? = target { id } else { nil }
  }

  private func focusRequestedButton() async {
    let hasLive = row(at: now).contains(where: \.isLive)
    switch focus {
    case .nextLaunch where model.nextLaunchText != nil && !hasLive: await Task.yield(); focused = .nextLaunch
    case .settings: await Task.yield(); focused = .settings
    default: break
    }
  }

  private func announceGoingLive() async {
    for await event in services.catalog.events() {
      guard case let .wentLive(videos) = event, let newest = videos.first else { continue }
      words.show()
      Announcer.post("\(newest.shortTitle ?? newest.title) is live.")
    }
  }

  private func keepTimeMoving() async {
    while !Task.isCancelled {
      guard let catalog = services.catalog.state.catalog,
            let wait = GalleryRules.secondsUntilRowChanges(in: catalog, now: services.time.now)
      else { return }
      do { try await services.time.sleep(for: wait) } catch { return }
      clock += 1
    }
  }
}
