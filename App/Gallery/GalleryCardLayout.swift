import CoreGraphics

enum GalleryCardLayout {
  static let width: CGFloat = 560
  static let spacing: CGFloat = 40
  static let cornerRadius: CGFloat = 30
  static let gapBelowBand: CGFloat = 24
  static let gapAboveCards: CGFloat = 24
  static let screenInset: CGFloat = 60

  /// A still, 14 under it, two title lines of 32 and a kind line of 34: the row's height with the longest titles.
  static let rowHeight: CGFloat = 292

  static func height(largeText: Bool) -> CGFloat { largeText ? 460 : 132 }
  static func gapAboveRow(largeText: Bool) -> CGFloat { largeText ? 24 : 40 }
}
