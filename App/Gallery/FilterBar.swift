import AdAstraCore
import SwiftUI

struct FilterBar: View {
  @Binding var filters: VideoFilters

  var body: some View {
    HStack(spacing: GlassMetrics.buttonSpacing) {
      FilterButtons(filters: $filters)
    }
  }
}
