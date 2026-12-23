import CoreText
import SwiftUI

enum TypeScale: CaseIterable {
  case clock, clockResting, display, title1, title2, title3, headline, callout
  case body, caption, captionSmall, small, label

  private static let dDin = "D-DIN"

  private enum Face {
    case fixed
    case scaled(Font.TextStyle)
    case apple(Font.TextStyle, Font.Weight)
  }

  var size: CGFloat {
    switch self {
    case .clock: 216
    case .clockResting: 128
    case .display: 96
    case .title1: 76
    case .title2: 57
    case .title3: 48
    case .headline: 38
    case .callout: 31
    case .body, .caption: 29
    case .captionSmall, .small: 25
    case .label: 23
    }
  }

  var lineHeight: CGFloat {
    switch self {
    case .clock: 216
    case .clockResting: 136
    case .display: 100
    case .title1: 88
    case .title2: 72
    case .title3: 56
    case .headline: 46
    case .callout: 42
    case .body: 36
    case .caption: 32
    case .captionSmall, .small, .label: 34
    }
  }

  var scalesWithSetting: Bool {
    if case .fixed = face { return false }
    return true
  }

  var font: Font {
    switch face {
    case .fixed: .custom(Self.dDin, fixedSize: size)
    case .scaled(let style): .custom(Self.dDin, size: size, relativeTo: style)
    case .apple(let style, let weight): .system(style, weight: weight)
    }
  }

  fileprivate var metricStyle: Font.TextStyle {
    switch face {
    case .fixed: .body
    case .scaled(let style), .apple(let style, _): style
    }
  }

  private var face: Face {
    switch self {
    case .clock, .clockResting, .display: .fixed
    case .title1: .scaled(.largeTitle)
    case .title2: .scaled(.title)
    case .title3: .scaled(.title2)
    case .headline: .scaled(.title3)
    case .callout: .scaled(.callout)
    case .caption: .scaled(.body)
    case .captionSmall: .scaled(.caption)
    case .body: .apple(.body, .medium)
    case .small: .apple(.caption, .regular)
    case .label: .apple(.caption2, .bold)
    }
  }
}

extension View {
  func typeStyle(_ scale: TypeScale) -> some View {
    modifier(TypeStyle(scale))
  }
}

private struct TypeStyle: ViewModifier {
  let scale: TypeScale
  @ScaledMetric private var scaledLineHeight: CGFloat

  init(_ scale: TypeScale) {
    self.scale = scale
    _scaledLineHeight = ScaledMetric(wrappedValue: scale.lineHeight, relativeTo: scale.metricStyle)
  }

  func body(content: Content) -> some View {
    content
      .font(scale.font)
      .lineHeight(.exact(points: scale.scalesWithSetting ? scaledLineHeight : scale.lineHeight))
  }
}
