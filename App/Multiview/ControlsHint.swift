import AdAstraCore
import SwiftUI

extension MultiviewModel {
  var showsHint: Bool { holdsTitles && !controls.isOpen && liveLine == nil }
  var showsControlsHint: Bool { soundID.map(opensControlsOnDown) ?? false }
  var showsFullScreenHint: Bool { soundID.flatMap(tile).map(promisesFullScreen) ?? false }
}

extension Animation {
  static func titleFade(reduceMotion: Bool) -> Animation {
    .easeOut(duration: reduceMotion ? ReducedMotion.duration : 0.35)
  }
}

struct ControlsHint: View {
  let multiview: MultiviewModel
  let strip: CGFloat

  private let assistive = AssistiveState.shared

  private var count: Int { multiview.tiles.count }

  private var place: TileRect {
    let clock = multiview.together.isOn
    var lines: [TileRect] = []
    if multiview.moreLine != nil { lines.append(TileLayout.moreLine(forPictures: max(2, count), strip: strip)) }
    if clock {
      lines.append(TogetherRules.clockFrame(
        forPictures: count, strip: strip, mode: multiview.together.mode, usesTerms: multiview.together.usesTerms
      ))
    }
    return TileLayout.hint(forPictures: count, strip: strip, avoiding: lines)
  }

  var body: some View {
    let fade = Animation.titleFade(reduceMotion: assistive.reduceMotion)
    let split = TileLayout.fullScreenHint(forPictures: count, strip: strip, moreLineInUse: multiview.moreLine != nil)
    ZStack(alignment: .topLeading) {
      placed(place) {
        ControlsHintLabel(
          showsFullScreen: multiview.showsFullScreenHint, includesFullScreen: split == nil,
          showsControls: multiview.showsControlsHint
        )
      }
      .opacity(multiview.showsHint ? 1 : 0)
      if let split {
        placed(split, alignment: multiview.moreLine == nil ? .center : .leading) { RemoteLabelView(label: .fullScreen) }
          .opacity(multiview.showsHint && multiview.showsFullScreenHint ? 1 : 0)
      }
    }
    .animation(fade, value: multiview.showsHint)
    .animation(fade, value: multiview.showsFullScreenHint)
    .animation(fade, value: multiview.showsControlsHint)
    .accessibilityHidden(true)
  }

  private func placed(
    _ place: TileRect, alignment: Alignment = .center, @ViewBuilder _ content: () -> some View
  ) -> some View {
    content().frame(width: place.width, height: place.height, alignment: alignment).offset(x: place.x, y: place.y)
  }
}

struct ControlsHintLabel: View {
  var showsFullScreen = true
  var includesFullScreen = true
  var showsControls = true

  var body: some View {
    HStack(spacing: 27) {
      if includesFullScreen { RemoteLabelView(label: .fullScreen).opacity(showsFullScreen ? 1 : 0) }
      RemoteLabelView(label: .controls).opacity(showsControls ? 1 : 0)
    }
  }
}
