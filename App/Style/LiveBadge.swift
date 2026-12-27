import SwiftUI

struct LiveBadge: View {
  @ScaledMetric(relativeTo: .caption2) private var height: CGFloat = TypeScale.label.lineHeight

  var body: some View {
    Text("LIVE")
      .tracking(0.4)
      .font(TypeScale.label.font)
      // A line height set on the text around the badge would move the word off its middle.
      .lineHeight(nil)
      .frame(height: height)
      .foregroundStyle(Palette.nearBlack)
      .padding(.horizontal, 12)
      .background(RoundedRectangle(cornerRadius: 8).fill(Palette.focusWhite))
  }
}
