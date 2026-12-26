import AdAstraCore
import SwiftUI

struct GalleryTopLine: View {
  static let firstWidth: CGFloat = 620
  static let addedWidth: CGFloat = 480

  let wanted: TopLineContent
  let focus: FocusState<GalleryFocus?>.Binding
  let onNextLaunch: (String) -> Void
  let onWatchLive: ([Video]) -> Void
  let onMultiview: () -> Void
  let onSearch: () -> Void
  let onSettings: () -> Void

  @Environment(\.dynamicTypeSize) private var textSize
  @State private var kept: TopLineContent?

  private var hasFocus: Bool {
    switch focus.wrappedValue {
    case .nextLaunch?, .multiview?, .addedLive?, .search?, .settings?: true
    default: false
    }
  }

  var body: some View {
    let shown = TopLineContent.next(
      current: kept ?? wanted, wanted: wanted, hasFocus: hasFocus, addedHasFocus: focus.wrappedValue == .addedLive
    )
    HStack(spacing: GlassMetrics.buttonSpacing) {
      if let first = shown.first { firstButton(first, in: shown) }
      if shown.hasMultiview { multiview }
      if let added = shown.added { addedButton(added, nextTo: shown.hasMultiview ? .multiview : .settings) }
      Spacer(minLength: GlassMetrics.buttonSpacing)
      if shown.hasMultiview { search }
      settings
    }
    .focusSection()
    .onChange(of: shown, initial: true) { _, new in kept = new }
  }

  private func firstButton(_ first: TopLineContent.First, in shown: TopLineContent) -> some View {
    Button {
      switch first {
      case let .nextLaunch(launchID, _): onNextLaunch(launchID)
      case .watchLive:
        let still = wanted.live.filter { video in shown.live.contains { $0.id == video.id } }
        if !still.isEmpty {
          onWatchLive(still)
        } else if shown.added != nil {
          focus.wrappedValue = .addedLive
        } else {
          kept = wanted
        }
      }
    } label: {
      HStack(spacing: 14) {
        switch first {
        case let .nextLaunch(_, text):
          Image(systemName: "clock")
          Text(text).lineLimit(1).truncationMode(.tail)
        case let .watchLive(name): watchLiveWords(name)
        }
      }
      .frame(maxWidth: GlassMetrics.contentWidth(buttonWidth: Self.firstWidth))
    }
    .buttonStyle(.capsuleGlass)
    .focused(focus, equals: .nextLaunch)
    .accessibilityLabel(first.label)
    .accessibilityIdentifier(Self.identifier(of: first))
  }

  private func addedButton(_ added: Video, nextTo neighbor: GalleryFocus) -> some View {
    Button {
      if let video = wanted.live.first(where: { $0.id == added.id }) {
        onWatchLive([video])
      } else {
        focus.wrappedValue = neighbor
      }
    } label: {
      // At the largest text the line has room for these two words only.
      HStack(spacing: 14) {
        if textSize.isAccessibilitySize { Text("Watch Live") } else { watchLiveWords(added.shortName) }
      }
      .frame(maxWidth: GlassMetrics.contentWidth(buttonWidth: Self.addedWidth))
    }
    .buttonStyle(.capsuleGlass)
    .focused(focus, equals: .addedLive)
    .accessibilityLabel("Watch Live, \(added.shortName)")
    .accessibilityIdentifier("watchLiveAdded")
  }

  @ViewBuilder private func watchLiveWords(_ name: String) -> some View {
    Image(systemName: "dot.radiowaves.left.and.right")
    HStack(spacing: 0) {
      Text("Watch Live, ").fixedSize()
      Text(name).lineLimit(1).truncationMode(.tail)
    }
  }

  private static func identifier(of first: TopLineContent.First) -> String {
    if case .watchLive = first { "watchLive" } else { "nextLaunchButton" }
  }

  private var multiview: some View {
    Button(action: onMultiview) {
      HStack(spacing: 14) {
        Image(systemName: "rectangle.split.2x1")
        Text("Multiview")
      }
    }
    .buttonStyle(.capsuleGlass)
    .fixedSize()
    .focused(focus, equals: .multiview)
    .accessibilityIdentifier("galleryMultiview")
  }

  private var search: some View {
    Button(action: onSearch) {
      Image(systemName: "magnifyingglass")
    }
    .buttonStyle(.capsuleGlass)
    .fixedSize()
    .focused(focus, equals: .search)
    .accessibilityLabel("Search")
    .accessibilityIdentifier("gallerySearch")
  }

  private var settings: some View {
    Button(action: onSettings) {
      Image(systemName: "gearshape")
    }
    .buttonStyle(.capsuleGlass)
    .fixedSize()
    .focused(focus, equals: .settings)
    .accessibilityLabel("Settings")
    .accessibilityIdentifier("settingsButton")
  }
}
