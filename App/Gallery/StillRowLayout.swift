import CoreGraphics

enum StillRowLayout {
  case gallery, panel

  static let largeTextTitleLines = 1

  func stillWidth(largeText: Bool) -> CGFloat {
    switch self {
    case .gallery: largeText ? 410 : 320
    case .panel: largeText ? 324 : 260
    }
  }

  func titleLines(largeText: Bool) -> Int {
    self == .panel && largeText ? Self.largeTextTitleLines : 2
  }

  var margin: CGFloat { self == .gallery ? 80 : 20 }
  var verticalInset: CGFloat { self == .gallery ? 0 : 22 }
  var showsKind: Bool { self == .gallery }
  var handlesBack: Bool { self == .gallery }
  var handlesPlayPause: Bool { self == .gallery }
  var clipsContent: Bool { self == .panel }
  var fixesHeight: Bool { self == .panel }
}
