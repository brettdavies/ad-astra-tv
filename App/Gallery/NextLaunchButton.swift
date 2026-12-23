import SwiftUI

struct NextLaunchButton: View {
  static let width: CGFloat = 620

  let text: String
  let onOpen: () -> Void

  var body: some View {
    Button(action: onOpen) {
      HStack(spacing: 14) {
        Image(systemName: "clock")
        Text(text)
          .lineLimit(1)
          .truncationMode(.tail)
      }
      .frame(maxWidth: GlassMetrics.contentWidth(buttonWidth: Self.width))
    }
    .buttonStyle(.capsuleGlass)
    .accessibilityLabel(text)
    .accessibilityIdentifier("nextLaunchButton")
  }
}
