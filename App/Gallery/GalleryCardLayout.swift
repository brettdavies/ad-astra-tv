import SwiftUI

enum GalleryCardLayout {
  static let width: CGFloat = 560
  static let spacing: CGFloat = 40
  static let cornerRadius: CGFloat = 30
  static let gapAboveCards: CGFloat = 24
  static let screenInset: CGFloat = 60

  /// A still, 14 under it, two title lines of 32 and a kind line of 34: the row's height with the longest titles.
  static let rowHeight: CGFloat = 292

  static func height(largeText: Bool) -> CGFloat { largeText ? 460 : 132 }

  /// Next to a two-line live notice (104 high) a three-line title (358) fits only with this gap at 10 or less.
  static func gapBelowBand(_ size: DynamicTypeSize) -> CGFloat { size.isAccessibilitySize ? 24 : 8 }

  /// Above the default size the title and captions grow while the card does not, so this gap gives way too.
  static func gapAboveRow(_ size: DynamicTypeSize) -> CGFloat {
    if size.isAccessibilitySize { return 24 }
    return isTrimmed(size) ? 16 : 40
  }

  private static func isTrimmed(_ size: DynamicTypeSize) -> Bool { size > .large && !size.isAccessibilitySize }
}
