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
  @State private var stills = StillInFocus()
  @State private var lastStill: String?
  @State private var described: String?
  @State private var gridWidth: CGFloat = 0
  @State private var clock = 0
  @State private var countedText = ""
  @Environment(\.dynamicTypeSize) private var textSize

  private var services: AppServices { model.services }

  private var now: Date {
    _ = clock
    return services.time.now
  }

  static func videos(in services: AppServices, now: Date) -> [Video] {
    services.catalog.state.catalog.map { VideoList.videos(in: $0, now: now) } ?? []
  }

  var body: some View {
    let now = now
    let results = memo.results(for: model.searchText, in: Self.videos(in: services, now: now))
    let columns = SearchContent.columnCount(for: textSize, width: gridWidth)
    SearchContent(
      results: results, described: results?.first { $0.id == described }, notice: TroubleRules.notice(for: services.catalog.state, now: now),
      columns: columns, now: now, calendar: .autoupdatingCurrent, places: services.savedPlaces,
      returnTarget: results?.first?.id, focus: $focused, position: $position, gridWidth: $gridWidth,
      arrows: arrows(results: results, columns: columns),
      onSelect: { model.openPage(of: $0) }, onTryAgain: { await services.tryAgain() }
    )
    .givesFocus(to: $stills, position: $position, focus: $focused)
    .searchable(text: $model.searchText, prompt: "Titles and descriptions")
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("searchScreen")
    .remoteButtons(situation(of: focused, in: groups(of: results), columns: columns)) { act in
      switch act {
      case .climbsToFirstStill: climb(results: results)
      case .playsStill: if let video = results?.first(where: { $0.id == focused }) { play(video) }
      }
    }
    .onChange(of: model.searchText) { stills.wanted = nil }
    .onChange(of: results?.map(\.id)) { old, new in
      // A livestream that starts or ends moves the stills, and the page doesn't follow the one in focus.
      if let focused, old?.firstIndex(of: focused) != new?.firstIndex(of: focused) { stills.wanted = focused }
    }
    .onAppear { takeReturnFocus(results: results) }
    .onChange(of: focused) { _, new in
      if let new { lastStill = new }
    }
    .task(id: focused) {
      // Focus can be nowhere for a moment on its way from one still to the next.
      if focused == nil { try? await Task.sleep(for: .milliseconds(200)) }
      if Task.isCancelled { return }
      described = focused
      await showWhole(focused)
    }
    .task(id: model.searchText) { await announceCount(of: results) }
    .announcesGoingLive(services: services)
    .movesWithTime(services: services, clock: $clock)
  }

  /// With few results the focus engine can leave a still's name and date below the screen.
  private func showWhole(_ id: String?) async {
    try? await Task.sleep(for: .milliseconds(300))
    guard !Task.isCancelled, let id, !stills.whole.contains(id) else { return }
    withAnimation(NoticeCover.ease) { position.scrollTo(id: id, anchor: .bottom) }
  }

  private func announceCount(of results: [Video]?) async {
    // The page starts its tasks again when Back leads to it.
    guard model.searchText != countedText else { return }
    countedText = model.searchText
    try? await services.time.sleep(for: 1)
    guard !Task.isCancelled, let results else { return }
    Announcer.post(results.isEmpty ? SearchContent.noMatch.title : SearchContent.countLine(results.count))
  }

  private func groups(of results: [Video]?) -> [MonthGroup] {
    results.map { [MonthGroups.single(title: "", videos: $0)] } ?? []
  }

  /// Where `focused` is, for the remote.
  private func situation(of focused: String?, in groups: [MonthGroup], columns: Int) -> SearchSituation {
    switch StillPlace(focused, in: groups, columns: columns) {
    case nil: .keyboard
    case .firstRow: .still
    case .below: .stillBelow
    }
  }

  private func arrows(results: [Video]?, columns: Int) -> StillArrows {
    let groups = groups(of: results)
    return StillArrows(ArrowTable.searchStill) { move, id, _ in
      switch move {
      case .stillBelow: if let below = MonthGroups.nearestBelow(id, in: groups, columns: columns) { focused = below }
      }
    }
  }

  private func climb(results: [Video]?) {
    withTransaction(Transaction(animation: nil)) { position.scrollTo(edge: .top) }
    stills.wanted = results?.first?.id
  }

  /// The stack gives focus back to the still that had it. Another video can have played since.
  private func takeReturnFocus(results: [Video]?) {
    guard case let .video(id) = model.returnFocus else { return }
    model.returnFocus = nil
    if id != lastStill, results?.contains(where: { $0.id == id }) == true { stills.wanted = id }
  }

  private func play(_ video: Video) {
    model.handle(.watch(video, WatchOptions()))
  }
}
