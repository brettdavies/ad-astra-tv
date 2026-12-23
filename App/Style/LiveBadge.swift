import SwiftUI

struct LiveBadge: View {
  @ScaledMetric(relativeTo: .caption2) private var height: CGFloat = 34

  var body: some View {
    Text("LIVE")
      .tracking(0.4)
      .typeStyle(.label)
      .foregroundStyle(Palette.nearBlack)
      .padding(.horizontal, 12)
      .frame(height: height)
      .background(RoundedRectangle(cornerRadius: 8).fill(Palette.focusWhite))
  }
}
