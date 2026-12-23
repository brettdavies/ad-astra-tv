import AdAstraCore
import SwiftUI

struct FilterBar: View {
  @Binding var filters: VideoFilters
  var onMultiview: (() -> Void)?
  var onSettings: (() -> Void)?
  var focus: FocusState<GalleryFocus?>.Binding?

  var body: some View {
    HStack(spacing: GlassMetrics.buttonSpacing) {
      FilterButtons(filters: $filters)
      if let onMultiview {
        Button(action: onMultiview) {
          HStack(spacing: 14) {
            Image(systemName: "rectangle.split.2x1")
            Text("Multiview")
          }
        }
        .buttonStyle(.capsuleGlass)
        .accessibilityIdentifier("galleryMultiview")
      }
      if let onSettings {
        Button(action: onSettings) {
          Image(systemName: "gearshape")
        }
        .buttonStyle(.capsuleGlass)
        .focusedIfBound(focus, equals: .settings)
        .accessibilityLabel("Settings")
        .accessibilityIdentifier("settingsButton")
      }
    }
  }
}

private extension View {
  @ViewBuilder func focusedIfBound(_ binding: FocusState<GalleryFocus?>.Binding?, equals value: GalleryFocus) -> some View {
    if let binding { focused(binding, equals: value) } else { self }
  }
}
