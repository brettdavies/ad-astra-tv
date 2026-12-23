import SwiftUI

enum MomentsLayout {
  static let spacing: CGFloat = 24
  static let inset = CGSize(width: 90, height: 40)
  static let panelWidth: CGFloat = 1920

  static func card(for size: DynamicTypeSize) -> CGSize {
    switch size {
    case ..<DynamicTypeSize.accessibility1: CGSize(width: 320, height: 168)
    case ..<DynamicTypeSize.accessibility4: CGSize(width: 410, height: 240)
    default: CGSize(width: 410, height: 290)
    }
  }

  static func panel(for size: DynamicTypeSize) -> CGSize {
    CGSize(width: panelWidth, height: card(for: size).height + 2 * inset.height)
  }
}
