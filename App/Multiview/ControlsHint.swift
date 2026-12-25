import AdAstraCore
import SwiftUI

extension MultiviewModel {
  /// Shows and fades with the titles, and gives way to the controls and to the "… is live" line.
  var showsHint: Bool { holdsTitles && !controls.isOpen && liveLine == nil }
}

extension Animation {
  static func titleFade(reduceMotion: Bool) -> Animation {
    .easeOut(duration: reduceMotion ? 0.12 : 0.35)
  }
}

struct ControlsHint: View {
  let multiview: MultiviewModel
  let strip: CGFloat

  private let assistive = AssistiveState.shared

  private var place: TileRect {
    let count = multiview.tiles.count
    let clock = multiview.together.isOn
    var lines: [TileRect] = []
    if multiview.moreLine != nil { lines.append(TileLayout.moreLine(forPictures: max(2, count), strip: strip)) }
    if clock {
      lines.append(TogetherRules.clockFrame(forPictures: count, strip: strip, mode: multiview.together.mode))
    }
    return TileLayout.hint(forPictures: count, strip: strip, clockOn: clock, avoiding: lines)
  }

  var body: some View {
    let place = place
    ControlsHintLabel()
      .frame(width: place.width, height: place.height)
      .offset(x: place.x, y: place.y)
      .opacity(multiview.showsHint ? 1 : 0)
      .animation(.titleFade(reduceMotion: assistive.reduceMotion), value: multiview.showsHint)
      .accessibilityHidden(true)
  }
}

struct ControlsHintLabel: View {
  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: "chevron.down").imageScale(.small)
      Text(ControlRules.controlsHint).typeStyle(.caption).lineLimit(1)
    }
    .foregroundStyle(Palette.coolWhite.opacity(0.8))
  }
}
