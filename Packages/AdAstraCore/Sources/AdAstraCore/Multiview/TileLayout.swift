import Foundation

public struct TileRect: Sendable, Equatable {
  public var x: Double
  public var y: Double
  public var width: Double
  public var height: Double

  public init(x: Double, y: Double, width: Double, height: Double) {
    self.x = x
    self.y = y
    self.width = width
    self.height = height
  }

  public var minX: Double { x }
  public var minY: Double { y }
  public var maxX: Double { x + width }
  public var maxY: Double { y + height }

  public func outset(by amount: Double) -> TileRect {
    TileRect(x: x - amount, y: y - amount, width: width + 2 * amount, height: height + 2 * amount)
  }

  public func union(_ other: TileRect) -> TileRect {
    let left = min(minX, other.minX)
    let top = min(minY, other.minY)
    return TileRect(x: left, y: top, width: max(maxX, other.maxX) - left, height: max(maxY, other.maxY) - top)
  }

  public func contains(_ other: TileRect) -> Bool {
    other.minX >= minX && other.maxX <= maxX && other.minY >= minY && other.maxY <= maxY
  }

  public func intersects(_ other: TileRect) -> Bool {
    minX < other.maxX && other.minX < maxX && minY < other.maxY && other.minY < maxY
  }
}

public struct TileFrame: Sendable, Equatable {
  public let picture: TileRect

  public var outline: TileRect { picture.outset(by: TileLayout.outlineGap + TileLayout.outlineWidth) }

  public var title: TileRect {
    TileRect(
      x: picture.x, y: picture.maxY + TileLayout.titleGap,
      width: picture.width, height: TileLayout.titleHeight
    )
  }

  public var bounds: TileRect { outline.union(title) }
}

public enum TileLayout {
  public static let maxPictures = 4
  public static let outlineGap = 3.0
  public static let outlineWidth = 5.0
  public static let titleGap = 10.0
  public static let titleHeight = 32.0

  private static let two = [frame(88, 277, 852, 479), frame(980, 277, 852, 479)]
  private static let three = [frame(88, 184, 1184, 666), frame(1312, 184, 520, 292), frame(1312, 558, 520, 292)]
  private static let four = [
    frame(220, 68, 720, 405), frame(980, 68, 720, 405), frame(220, 569, 720, 405), frame(980, 569, 720, 405),
  ]

  public static func frames(forPictures count: Int) -> [TileFrame] {
    switch count {
    case ..<1: []
    case 1: [two[0]]
    case 2: two
    case 3: three
    default: four
    }
  }

  private static func frame(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> TileFrame {
    TileFrame(picture: TileRect(x: x, y: y, width: width, height: height))
  }
}
