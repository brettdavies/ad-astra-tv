import SwiftUI

struct NextLaunchButton: View {
  static let width: CGFloat = 620

  let text: String
  var isCapped = true
  let onOpen: () -> Void

  var body: some View {
    Button(action: onOpen) {
      HStack(spacing: 14) {
        Image(systemName: "clock")
        Text(text)
          .lineLimit(1)
          .truncationMode(.tail)
      }
      .frame(maxWidth: isCapped ? GlassMetrics.contentWidth(buttonWidth: Self.width) : .infinity)
    }
    .buttonStyle(.capsuleGlass)
    .accessibilityLabel(text)
    .accessibilityIdentifier("nextLaunchButton")
  }
}
