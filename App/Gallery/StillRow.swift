import AdAstraCore
import SwiftUI

struct StillRow: View {
  static let spacing: CGFloat = 40
  static let margin = StillRowLayout.gallery.margin

  let items: [StillRowItem]
  let focus: FocusState<GalleryFocus?>.Binding
  let onSelect: (Video) -> Void
  let onPlayPause: ((Video) -> Void)?
  let layout: StillRowLayout
  let isDimmed: Bool
  /// Where the focus is in the row, for the remote. Nil where the row answers no press.
  let situation: GallerySituation?
  /// Each change puts the row back at its first still.
  let resets: Int

  @Environment(\.dynamicTypeSize) private var textSize
  @State private var position: ScrollPosition
  @State private var offset: CGFloat = 0
  @State private var lastStill: GalleryFocus?

  init(
    items: [StillRowItem], focus: FocusState<GalleryFocus?>.Binding, start: GalleryFocus?,
    layout: StillRowLayout = .gallery, isDimmed: Bool = false, resets: Int = 0, situation: GallerySituation?,
    onPlayPause: ((Video) -> Void)? = nil, onSelect: @escaping (Video) -> Void
  ) {
    self.items = items
    self.focus = focus
    self.layout = layout
    self.isDimmed = isDimmed
    self.resets = resets
    self.situation = situation
    self.onSelect = onSelect
    self.onPlayPause = onPlayPause
    _lastStill = State(initialValue: start)
    let held = items.dropFirst().first { start == .video($0.id) }
    _position = State(initialValue: held.map { ScrollPosition(id: $0.id, anchor: .center) } ?? ScrollPosition(edge: .leading))
  }

  private var largeText: Bool { textSize.isAccessibilitySize }
  private var stillWidth: CGFloat { layout.stillWidth(largeText: largeText) }

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(alignment: .top, spacing: Self.spacing) {
        ForEach(items) { stillButton($0) }
      }
      .scrollTargetLayout()
    }
    .contentMargins(.horizontal, layout.margin, for: .scrollContent)
    .contentMargins(.vertical, layout.verticalInset, for: .scrollContent)
    .scrollClipDisabled(!layout.clipsContent)
    .scrollPosition($position)
    .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x + $0.contentInsets.leading } action: { _, new in offset = new }
    .onChange(of: items.map(\.id)) { old, new in keepInPlace(old: old, new: new) }
    .onChange(of: resets) {
      lastStill = nil
      withTransaction(Transaction(animation: nil)) { position.scrollTo(edge: .leading) }
    }
    .focusSection()
    .defaultFocus(focus, returnTarget, priority: .userInitiated)
    .onChange(of: focus.wrappedValue) { _, new in
      if let new, isInRow(new) { lastStill = new }
    }
    .remoteButtons(situation) { act in
      switch act {
      case .climbsToFirstStill: backToFirst()
      case .playsStill: playFocused()
      }
    }
  }

  private var firstTarget: GalleryFocus? {
    items.first.map { .video($0.id) }
  }

  private var returnTarget: GalleryFocus? {
    guard let lastStill, isInRow(lastStill) else { return firstTarget }
    return lastStill
  }

  private func isInRow(_ target: GalleryFocus) -> Bool {
    switch target {
    case let .video(id): items.contains { $0.id == id }
    default: false
    }
  }

  private func backToFirst() {
    guard let firstTarget else { return }
    withTransaction(Transaction(animation: nil)) { position.scrollTo(edge: .leading) }
    focus.wrappedValue = firstTarget
  }

  private func keepInPlace(old: [String], new: [String]) {
    // A row at its start without focus stays there, so that a new first still is on the screen.
    guard offset >= 1 || focus.wrappedValue.map(isInRow) == true else { return }
    let held = old.first { lastStill == .video($0) } ?? old.first
    guard let held, let before = old.firstIndex(of: held), let after = new.firstIndex(of: held), after != before
    else { return }
    withTransaction(Transaction(animation: nil)) {
      position.scrollTo(x: max(0, offset + CGFloat(after - before) * (stillWidth + Self.spacing)))
    }
  }

  private func playFocused() {
    guard case let .video(id) = focus.wrappedValue, let item = items.first(where: { $0.id == id }) else { return }
    (onPlayPause ?? onSelect)(item.video)
  }

  private func stillButton(_ item: StillRowItem) -> some View {
    StillRowButton(
      item: item, width: stillWidth, showsCaption: layout.showsCaption,
      titleLines: layout.titleLines(largeText: largeText), isDimmed: isDimmed,
      fixesHeight: layout.fixesHeight
    ) {
      onSelect(item.video)
    }
    .focused(focus, equals: .video(item.id))
  }
}
