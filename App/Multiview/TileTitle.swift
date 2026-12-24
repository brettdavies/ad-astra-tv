import AdAstraCore
import SwiftUI

struct TileTitle: View {
  let tile: TileModel
  let hasSound: Bool
  let width: CGFloat
  let height: CGFloat
  var moment: String?
  var insets = TitleInsets(leading: 0, trailing: 0)

  private let assistive = AssistiveState.shared

  private var isLiveNow: Bool { tile.video.isLive && tile.phase == .playing }
  private var label: String? { moment ?? (isLiveNow ? tile.headsUp : nil) }
  private var usable: CGFloat { width - insets.leading - insets.trailing }

  var body: some View {
    Group {
      if let label, TileLayout.isNarrow(usable) {
        HStack(spacing: 12) {
          speaker
          Text(label).typeStyle(.caption).lineLimit(1).truncationMode(.tail)
        }
      } else {
        FittedTitle(tile.video.shortTitle ?? tile.video.title, limit: usable - speakerWidth, scale: .caption) {
          accessories(label)
        }
      }
    }
    .foregroundStyle(Palette.text(hasSound ? .primary : .unheard, increaseContrast: assistive.increaseContrast))
    .frame(width: usable, height: height, alignment: .leading)
    .padding(.leading, insets.leading)
    .frame(width: width, alignment: .leading)
  }

  private var speakerWidth: CGFloat { hasSound ? 44 : 0 }

  @ViewBuilder private var speaker: some View {
    if hasSound { Image(systemName: "speaker.wave.2.fill").imageScale(.small) }
  }

  private func accessories(_ label: String?) -> some View {
    HStack(spacing: 12) {
      speaker
      if let label {
        Text(label).typeStyle(.label)
      } else if let behind = tile.behind, isLiveNow {
        Text(behind).typeStyle(.label)
      } else if isLiveNow {
        LiveBadge()
      }
    }
  }
}
