import AdAstraCore
import SwiftUI

struct LiveLineView: View {
  let multiview: MultiviewModel
  let strip: CGFloat

  var body: some View {
    if let line = multiview.liveLine {
      text(line.words, identifier: "liveLine")
    } else if let more = multiview.moreLine {
      text(more, identifier: "moreLive")
    }
  }

  private func text(_ words: String, identifier: String) -> some View {
    let frame = TileLayout.moreLine(forPictures: max(2, multiview.tiles.count), strip: strip)
    return Text(words)
      .typeStyle(.caption)
      .foregroundStyle(Palette.coolWhite.opacity(identifier == "liveLine" ? 1 : 0.8))
      .lineLimit(1)
      .minimumScaleFactor(0.8)
      .frame(width: frame.width, height: frame.height)
      .offset(x: frame.x, y: frame.y)
      .accessibilityIdentifier(identifier)
  }
}
