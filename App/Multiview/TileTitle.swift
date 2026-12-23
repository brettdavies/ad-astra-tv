import AdAstraCore
import SwiftUI

struct TileTitle: View {
  let tile: TileModel
  let hasSound: Bool
  let width: CGFloat

  private let assistive = AssistiveState.shared

  private var showsBadge: Bool { tile.video.isLive && tile.behind == nil && tile.phase == .playing }

  var body: some View {
    FittedTitle(tile.video.shortTitle ?? tile.video.title, limit: width - speakerWidth, scale: .caption) {
      accessories
    }
    .foregroundStyle(Palette.text(hasSound ? .primary : .unheard, increaseContrast: assistive.increaseContrast))
    .heldToTileTextSize()
    .frame(width: width, height: TileLayout.titleHeight, alignment: .leading)
  }

  private var speakerWidth: CGFloat { hasSound ? 44 : 0 }

  private var accessories: some View {
    HStack(spacing: 12) {
      if hasSound { Image(systemName: "speaker.wave.2.fill").imageScale(.small) }
      if showsBadge { LiveBadge() }
      if let behind = tile.behind, tile.phase == .playing { Text(behind).typeStyle(.label) }
    }
  }
}

extension View {
  /// The strips between pictures are 34 high and the pictures stay put at every text size, so larger text would
  /// overrun the badge, the neighbouring picture and the "more live" line.
  func heldToTileTextSize() -> some View {
    dynamicTypeSize(...DynamicTypeSize.large)
  }
}
