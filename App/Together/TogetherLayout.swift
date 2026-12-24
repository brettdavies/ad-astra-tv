import SwiftUI

enum TogetherLayout {
  static let listX: CGFloat = 1450
  static let listWidth: CGFloat = 390
  static let listTop: CGFloat = 172
  static let titleTop: CGFloat = 60
  static let menusGap: CGFloat = 24
  static let rowHeight: CGFloat = 64
  static let startID = "start"

  static func columns(for size: DynamicTypeSize) -> Int { size.isAccessibilitySize ? 2 : 3 }

  static let rowPrefix = "chosen-"

  static func rowID(_ videoID: String) -> String { rowPrefix + videoID }

  static func isList(_ focusID: String) -> Bool { focusID == startID || focusID.hasPrefix(rowPrefix) }
}
