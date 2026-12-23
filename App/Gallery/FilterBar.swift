import AdAstraCore
import SwiftUI

struct FilterBar: View {
  @Binding var filters: VideoFilters
  var onMultiview: (() -> Void)?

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
    }
  }
}
