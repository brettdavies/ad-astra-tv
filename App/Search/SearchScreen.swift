import AdAstraCore
import SwiftUI

/// Holds the word index and the last results between renders. It is not observable, so reading it in `body` adds no update.
@MainActor
private final class SearchMemo {
  private var videos: [Video]?
  private var search = VideoSearch(videos: [])
  private var text: String?
  private var results: [Video]?

  func results(for text: String, in list: [Video]) -> [Video]? {
    if videos != list {
      videos = list
      search = VideoSearch(videos: list)
      self.text = nil
    }
    if self.text != text {
      self.text = text
      results = search.results(for: text)
    }
    return results
  }
}

struct SearchScreen: View {
  @Bindable var model: AppModel

  @FocusState private var focused: String?
  @State private var memo = SearchMemo()
  @State private var position = ScrollPosition()
  @State private var pendingFocus: String?
  @State private var returnTarget: String?
  @State private var described: String?
  @State private var gridWidth: CGFloat = 0
  @State private var clock = 0
  @State private var rebuilds = 0
  @State private var isFirstRun = true
  @Environment(\.dynamicTypeSize) private var textSize

  init(model: AppModel, focus: String?) {
    self.model = model
    _pendingFocus = State(initialValue: focus)
    _returnTarget = State(initialValue: focus)
  }

  private var services: AppServices { model.services }

  private var now: Date {
    _ = clock
    return services.time.now
  }

  static func videos(in services: AppServices, now: Date) -> [Video] {
    services.catalog.state.catalog.map { VideoList.videos(in: $0, filters: VideoFilters(), now: now) } ?? []
  }

  var body: some View {
    let now = now
    let results = memo.results(for: model.searchText, in: Self.videos(in: services, now: now))
    let columns = SearchContent.columnCount(for: textSize, width: gridWidth)
    let held = returnTarget.flatMap { id in results?.contains { $0.id == id } == true ? id : nil }
    SearchContent(
      results: results, described: results?.first { $0.id == described }, notice: TroubleRules.notice(for: services.catalog.state, filters: VideoFilters(), now: now),
      columns: columns, now: now, calendar: .autoupdatingCurrent, places: services.savedPlaces,
      returnTarget: held ?? results?.first?.id, focus: $focused, position: $position, gridWidth: $gridWidth,
      onAppearing: focusIfReturning, onSelect: { model.openPage(of: $0) }, onNoticeButton: { await services.perform($0) }
    )
    .id(rebuilds)
    .searchable(text: $model.searchText, prompt: "Titles and descriptions")
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("searchScreen")
    .onExitCommand { back(results: results, columns: columns) }
    .onPlayPauseCommand { if let id = focused, let video = results?.first(where: { $0.id == id }) { play(video) } }
    .task(id: gridWidth > 0 ? held : nil) {
      // The number of columns, and with it the still's place, is known once the page has its width.
      guard gridWidth > 0, let id = held else { return }
      position.scrollTo(id: id, anchor: .center)
      returnTarget = nil
    }
    .onChange(of: model.searchText) {
      pendingFocus = nil
      returnTarget = nil
    }
    .onChange(of: results?.map(\.id)) { old, new in
      // A livestream that starts or ends moves the stills, and the page doesn't follow the one in focus.
      if let focused, old?.firstIndex(of: focused) != new?.firstIndex(of: focused) { returnTarget = focused }
    }
    .onChange(of: focused) { _, new in
      if new == pendingFocus { pendingFocus = nil }
      if let new { model.placeOnPage = .search(focus: new) }
    }
    .task(id: focused) {
      // Focus can be nowhere for a moment on its way from one still to the next.
      if focused == nil { try? await Task.sleep(for: .milliseconds(200)) }
      if !Task.isCancelled { described = focused }
    }
    .task(id: model.searchText) { await announceCount(of: results) }
    .announcesGoingLive(services: services)
    .movesWithTime(services: services, clock: $clock)
  }

  private func announceCount(of results: [Video]?) async {
    if isFirstRun {
      isFirstRun = false
      return
    }
    try? await services.time.sleep(for: 1)
    guard !Task.isCancelled, let results else { return }
    Announcer.post(results.isEmpty ? SearchContent.noMatch.title : SearchContent.countLine(results.count))
  }

  private func back(results: [Video]?, columns: Int) {
    let groups = results.map { [MonthGroups.single(title: "", videos: $0)] } ?? []
    guard AllVideosBack.destination(focused: focused, groups: groups, columns: columns, hasYearMenu: true) == .top else {
      return model.leaveSearch()
    }
    withTransaction(Transaction(animation: nil)) { position.scrollTo(edge: .top) }
    let first = results?.first?.id
    pendingFocus = first
    focused = first
    Task {
      // After a return from the player, the focus engine can hold on to a card that the jump took off the screen, and
      // then refuses every other. Only a new grid frees it.
      try? await Task.sleep(for: .milliseconds(100))
      guard focused == nil else { return }
      pendingFocus = first
      position = ScrollPosition()
      rebuilds += 1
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
