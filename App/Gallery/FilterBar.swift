import AdAstraCore
import SwiftUI

struct FilterBar: View {
  @Binding var filters: VideoFilters
  var onMultiview: (() -> Void)?
  var onSettings: (() -> Void)?

  var body: some View {
    HStack(spacing: GlassMetrics.buttonSpacing) {
      FilterButtons(filters: $filters)
      if let onMultiview {
        FilterBarIcon(symbol: "rectangle.split.2x2", label: "Multiview", action: onMultiview)
      }
      if let onSettings {
        FilterBarIcon(symbol: "gearshape.fill", label: "Settings", action: onSettings)
      }
    }
  }
}

private struct FilterBarIcon: View {
  let symbol: String
  let label: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol).typeStyle(.body)
    }
    .buttonStyle(CircleGlassButtonStyle())
    .accessibilityLabel(label)
  }
}

private struct CircleGlassButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    CircleGlassBody(label: configuration.label)
  }
}

private struct CircleGlassBody: View {
  let label: ButtonStyleConfiguration.Label
  @Environment(\.isFocused) private var isFocused
  @ScaledMetric(relativeTo: .body) private var size = GlassMetrics.buttonHeight
  private let assistive = AssistiveState.shared

  var body: some View {
    label
      .foregroundStyle(isFocused ? Palette.nearBlack : Palette.coolWhite)
      .frame(width: size, height: size)
      .glassSurface(in: Circle(), isFocused: isFocused)
      .scaleEffect(isFocused && !assistive.reduceMotion ? 1.07 : 1)
      .animation(.easeOut(duration: assistive.reduceMotion ? 0.12 : 0.22), value: isFocused)
  }
}
