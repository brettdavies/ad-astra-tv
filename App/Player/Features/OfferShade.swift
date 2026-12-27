import SwiftUI

/// Darkens the picture's bottom right corner, so the white words on AVKit's clear buttons read over any scene.
struct OfferShade: View {
  let buttonCount: Int

  private static let strength = 0.66
  private static let fade: CGFloat = 320
  private static let height: CGFloat = 440
  // AVKit's buttons keep one size at every text size. Two reach this far from the right edge.
  private static let twoButtons: CGFloat = 740
  private static let button: CGFloat = 290

  private var width: CGFloat {
    Self.twoButtons + CGFloat(max(0, buttonCount - 2)) * Self.button + Self.fade
  }

  var body: some View {
    Palette.nearBlack.opacity(Self.strength)
      .mask { Self.ramp(over: Self.fade / width, from: .leading, to: .trailing) }
      .mask { Self.ramp(over: Self.fade / Self.height, from: .top, to: .bottom) }
      .frame(width: width, height: Self.height)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
      .ignoresSafeArea()
  }

  /// Eases in and out, because a straight ramp shows a line where it starts and ends.
  private static func ramp(over length: CGFloat, from start: UnitPoint, to end: UnitPoint) -> LinearGradient {
    let stops = stride(from: 0.0, through: 1.0, by: 0.125).map { step in
      Gradient.Stop(color: .black.opacity(step * step * (3 - 2 * step)), location: step * length)
    }
    return LinearGradient(stops: stops, startPoint: start, endPoint: end)
  }
}
