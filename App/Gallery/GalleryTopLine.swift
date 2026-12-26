import AdAstraCore
import SwiftUI

struct GalleryTopLine: View {
  static let firstWidth: CGFloat = 620

  let wanted: TopLineContent
  let focus: FocusState<GalleryFocus?>.Binding
  let onNextLaunch: (String) -> Void
  let onWatchLive: () -> Void
  let onMultiview: () -> Void
  let onSearch: () -> Void
  let onSettings: () -> Void

  @State private var kept: TopLineContent?

  private var hasFocus: Bool {
    switch focus.wrappedValue {
    case .nextLaunch?, .multiview?, .search?, .settings?: true
    default: false
    }
  }

  var body: some View {
    let shown = TopLineContent.next(current: kept ?? wanted, wanted: wanted, hasFocus: hasFocus)
    HStack(spacing: GlassMetrics.buttonSpacing) {
      if let first = shown.first { firstButton(first) }
      if shown.hasMultiview { multiview }
      Spacer(minLength: GlassMetrics.buttonSpacing)
      if shown.hasMultiview { search }
      settings
    }
    .focusSection()
    .onChange(of: shown, initial: true) { _, new in kept = new }
  }

  private func firstButton(_ first: TopLineContent.First) -> some View {
    Button {
      switch first {
      case let .nextLaunch(launchID, _): onNextLaunch(launchID)
      case .watchLive: if case .watchLive = wanted.first { onWatchLive() } else { kept = wanted }
      }
    } label: {
      HStack(spacing: 14) {
        switch first {
        case let .nextLaunch(_, text):
          Image(systemName: "clock")
          Text(text).lineLimit(1).truncationMode(.tail)
        case let .watchLive(name):
          Image(systemName: "dot.radiowaves.left.and.right")
          HStack(spacing: 0) {
            Text("Watch Live, ").fixedSize()
            Text(name).lineLimit(1).truncationMode(.tail)
          }
        }
      }
      .frame(maxWidth: GlassMetrics.contentWidth(buttonWidth: Self.firstWidth))
    }
    .buttonStyle(.capsuleGlass)
    .focused(focus, equals: .nextLaunch)
    .accessibilityLabel(first.label)
    .accessibilityIdentifier(Self.identifier(of: first))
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
