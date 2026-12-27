import AdAstraCore
import SwiftUI

struct LiveLineView: View {
  let multiview: MultiviewModel
  let strip: CGFloat
  private let assistive = AssistiveState.shared

  var body: some View {
    if let words = multiview.liveWords {
      text(words, tone: .primary, identifier: "liveLine")
    } else if let more = multiview.moreLine {
      text(more, tone: .supporting, identifier: "moreLive")
        .opacity(multiview.holdsTitles ? 1 : 0)
        .animation(.titleFade(reduceMotion: assistive.reduceMotion), value: multiview.holdsTitles)
    }
  }

  private func text(_ words: String, tone: TextTone, identifier: String) -> some View {
    let frame = TileLayout.moreLine(forPictures: max(2, multiview.tiles.count), strip: strip)
    return Text(words)
      .typeStyle(.caption)
      .foregroundStyle(Palette.text(tone, increaseContrast: assistive.increaseContrast))
      .lineLimit(1)
      .minimumScaleFactor(0.8)
      .frame(width: frame.width, height: frame.height)
      .offset(x: frame.x, y: frame.y)
      .accessibilityIdentifier(identifier)
  }
}
