import SwiftUI

enum Palette {
  static let nearBlack = Color(hex: 0x080808)
  static let playerBlack = Color(hex: 0x000000)
  static let restBlack = Color(hex: 0x050507)
  static let stillGray = Color(hex: 0x1C1C20)
  static let solidControl = Color(hex: 0x2C2D35)
  static let coolWhite = Color(hex: 0xF0F0FA)
  static let focusWhite = Color(hex: 0xF4F4FB)

  static func text(_ tone: TextTone, increaseContrast: Bool) -> Color {
    increaseContrast ? coolWhite : coolWhite.opacity(tone.opacity)
  }
}

enum TextTone {
  case primary
  case supporting
  case unheard

  var opacity: Double {
    switch self {
    case .primary: 1
    case .supporting: 0.8
    case .unheard: 0.72
    }
  }
}

struct FootageTint: Sendable, Equatable {
  static let floor = 8.0 / 255
  static let ceiling = 25.0 / 255
  static let fallback = FootageTint(red: floor, green: floor, blue: floor)

  let red: Double
  let green: Double
  let blue: Double

  init(red: Double, green: Double, blue: Double) {
    self.red = red
    self.green = green
    self.blue = blue
  }

  init(averaging red: Double, _ green: Double, _ blue: Double) {
    let peak = max(red, green, blue)
    let scale = peak > Self.ceiling ? Self.ceiling / peak : 1
    self.init(
      red: max(red * scale, Self.floor),
      green: max(green * scale, Self.floor),
      blue: max(blue * scale, Self.floor)
    )
  }

  var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: 1) }
}

private extension Color {
  init(hex: UInt32) {
    self.init(
      .sRGB,
      red: Double((hex >> 16) & 0xFF) / 255,
      green: Double((hex >> 8) & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255,
      opacity: 1
    )
  }
}
