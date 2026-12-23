import AdAstraCore
import SwiftUI

struct StillRow: View {
  static let spacing: CGFloat = 40
  static let margin = StillRowLayout.gallery.margin
  private static let allVideosID = "all-videos"

  let items: [StillRowItem]
  let focus: FocusState<GalleryFocus?>.Binding
  let onSelect: (Video) -> Void
  let onAllVideos: (() -> Void)?
  let layout: StillRowLayout
  let isDimmed: Bool

  @Environment(\.dynamicTypeSize) private var textSize
  @State private var position: ScrollPosition
  @State private var offset: CGFloat = 0
  @State private var lastStill: GalleryFocus?

  init(
    items: [StillRowItem], focus: FocusState<GalleryFocus?>.Binding, start: GalleryFocus?,
    layout: StillRowLayout = .gallery, isDimmed: Bool = false,
    onAllVideos: (() -> Void)? = nil, onSelect: @escaping (Video) -> Void
  ) {
    self.items = items
    self.focus = focus
    self.layout = layout
    self.isDimmed = isDimmed
    self.onAllVideos = onAllVideos
    self.onSelect = onSelect
    _lastStill = State(initialValue: start)
    _position = State(initialValue: ScrollPosition(edge: start == .allVideos ? .trailing : .leading))
  }

  private var largeText: Bool { textSize.isAccessibilitySize }
  private var stillWidth: CGFloat { layout.stillWidth(largeText: largeText) }

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(alignment: .top, spacing: Self.spacing) {
        ForEach(items) { stillButton($0) }
        if let onAllVideos { allVideosButton(onAllVideos) }
      }
      .scrollTargetLayout()
    }
    .contentMargins(.horizontal, layout.margin, for: .scrollContent)
    .contentMargins(.vertical, layout.verticalInset, for: .scrollContent)
    .scrollClipDisabled(!layout.clipsContent)
    .scrollPosition($position)
    .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x + $0.contentInsets.leading } action: { _, new in offset = new }
    .onChange(of: items.map(\.id)) { old, new in keepInPlace(old: old, new: new) }
    .focusSection()
    .defaultFocus(focus, returnTarget, priority: .userInitiated)
    .onChange(of: focus.wrappedValue) { _, new in
      if let new, isInRow(new) { lastStill = new }
    }
    .onExitCommand(perform: exitAction)
    .onPlayPauseCommand(perform: playPauseAction)
  }

  private var exitAction: (() -> Void)? { layout.handlesBack ? backToFirst : nil }
  private var playPauseAction: (() -> Void)? { layout.handlesPlayPause ? { playFocused() } : nil }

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
    case .allVideos: onAllVideos != nil
    default: false
    }
  }

  private var backToFirst: (() -> Void)? {
    guard let firstTarget, let current = focus.wrappedValue, current != firstTarget else { return nil }
    return {
      withTransaction(Transaction(animation: nil)) { position.scrollTo(edge: .leading) }
      focus.wrappedValue = firstTarget
    }
  }

  private func keepInPlace(old: [String], new: [String]) {
    guard let first = old.first, let added = new.firstIndex(of: first), added > 0 else { return }
    withTransaction(Transaction(animation: nil)) {
      position.scrollTo(x: offset + CGFloat(added) * (stillWidth + Self.spacing))
    }
  }

  private func playFocused() {
    guard case let .video(id) = focus.wrappedValue, let item = items.first(where: { $0.id == id }) else { return }
    onSelect(item.video)
  }

  private func stillButton(_ item: StillRowItem) -> some View {
    StillRowButton(
      item: item, width: stillWidth, showsKind: layout.showsKind,
      titleLines: layout.titleLines(largeText: largeText), isDimmed: isDimmed,
      fixesHeight: layout.fixesHeight
    ) {
      onSelect(item.video)
    }
    .focused(focus, equals: .video(item.id))
  }

  private func allVideosButton(_ action: @escaping () -> Void) -> some View {
    Button(action: action) {
      StillCard(title: "All Videos", kind: "", pictureURL: nil, isLive: false, progress: nil, width: stillWidth)
        .overlay(alignment: .top) {
          Image(systemName: "square.grid.2x2")
            .typeStyle(.title3)
            .foregroundStyle(Palette.coolWhite)
            .frame(width: stillWidth, height: (stillWidth * 9 / 16).rounded())
        }
    }
    .buttonStyle(StillRowButtonStyle(stillWidth: stillWidth))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("All Videos")
    .accessibilityIdentifier("allVideos")
    .accessibilityAddTraits(.isButton)
    .focused(focus, equals: .allVideos)
    .id(Self.allVideosID)
  }
}
