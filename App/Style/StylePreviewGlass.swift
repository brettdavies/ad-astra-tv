#if DEBUG
import SwiftUI

struct GlassSamples: View {
  private static let panel = CGSize(width: 380, height: 100)
  private static let stripeWidth: CGFloat = 6
  private static let stripeColors: [Color] = [
    .white, .black, .white, .red, .white, .yellow, .white, .cyan,
  ]

  var body: some View {
    VStack(spacing: 20) {
      sample("glass.white") { Color.white }
      sample("glass.black") { Color.black }
      sample("glass.stripes") { stripes }
    }
    .allowsHitTesting(false)
  }

  private var stripes: some View {
    HStack(spacing: 0) {
      ForEach(0 ..< 64, id: \.self) { index in
        Self.stripeColors[index % Self.stripeColors.count].frame(width: Self.stripeWidth)
      }
    }
  }

  private func sample(_ identifier: String, @ViewBuilder behind: () -> some View) -> some View {
    ZStack {
      behind()
      Text("Liftoff")
        .typeStyle(.body)
        .foregroundStyle(Palette.coolWhite)
        .padding(.horizontal, GlassMetrics.buttonInset)
        .frame(height: GlassMetrics.buttonHeight)
        .glassSurface(in: Capsule())
        .accessibilityElement()
        .accessibilityLabel("Liftoff")
        .accessibilityIdentifier(identifier)
    }
    .frame(width: Self.panel.width, height: Self.panel.height)
    .clipped()
  }
}
#endif
