import SwiftUI

enum MomentsLayout {
  static let spacing: CGFloat = 40
  static let margin = StillRowLayout.panel.margin
  static let verticalInset: CGFloat = 40
  static let panelWidth: CGFloat = 1920
  /// AVKit sizes an info-panel tab from its hosting view's fitting size, which includes the view's bottom safe-area inset. A
  /// reopened panel still carries the inset of its last closing (up to 372 pt, 10 pt once settled), so the tab would open that
  /// much taller and the panel would sit too high. A tab's controller sets `safeAreaRegions = []` and its view pads the bottom
  /// by this settled value.
  static let settledBottomInset: CGFloat = 10

  static func card(for size: DynamicTypeSize) -> CGSize {
    switch size {
    case ..<DynamicTypeSize.xLarge: CGSize(width: 320, height: 168)
    case ..<DynamicTypeSize.accessibility4: CGSize(width: 410, height: 240)
    default: CGSize(width: 410, height: 290)
    }
  }

  /// The card to put at the left margin: the first one, unless `target` needs the row moved to be wholly inside both margins.
  static func firstShown(target: Int, cardWidth: CGFloat) -> Int {
    max(0, target - Int((panelWidth - 2 * margin - cardWidth) / (cardWidth + spacing)))
  }

  static func panel(for size: DynamicTypeSize) -> CGSize {
    CGSize(width: panelWidth, height: card(for: size).height + 2 * verticalInset)
  }
}
