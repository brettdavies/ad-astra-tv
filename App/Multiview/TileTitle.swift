import AdAstraCore
import SwiftUI

struct TileTitle: View {
  let tile: TileModel
  let hasSound: Bool
  let width: CGFloat
  let height: CGFloat
  var moment: String?
  var insets = TitleInsets(leading: 0, trailing: 0)
  var alignment = Alignment.leading

  @Environment(\.dynamicTypeSize) private var textSize
  private let assistive = AssistiveState.shared

  private var isLiveNow: Bool { tile.video.isLive && tile.phase == .playing && !tile.isReconnecting }
  private var headsUp: String? { isLiveNow ? tile.headsUp : nil }
  private var usable: CGFloat { width - insets.leading - insets.trailing }
  var showsSpeaker: Bool { hasSound && tile.phase != .ended }

  var body: some View {
    Group {
      if let moment {
        MomentLine(largestText: textSize.isAccessibilitySize) {
          Text(tile.video.shortName).typeStyle(.caption).lineLimit(1).truncationMode(.tail)
          momentSpeaker.fixedSize()
          Text(moment).typeStyle(.caption).fixedSize().frame(minWidth: 0, maxWidth: .infinity, alignment: .leading).clipped()
        }
      } else {
        ViewThatFits(in: .horizontal) {
          if let headsUp {
            FittedTitle(tile.video.shortName, limit: .infinity, scale: .caption) { accessories(headsUp) }
            FittedTitle(tile.video.shortName, limit: .infinity, scale: .caption) { accessories(TileWords.short(headsUp)) }
          }
          FittedTitle(tile.video.shortName, limit: usable, scale: .caption) { accessories(nil) }
        }
      }
    }
    .foregroundStyle(Palette.text(hasSound ? .primary : .unheard, increaseContrast: assistive.increaseContrast))
    .frame(width: usable, height: height, alignment: alignment)
    .padding(.leading, insets.leading)
    .frame(width: width, alignment: .leading)
  }

  @ViewBuilder private var speaker: some View {
    if showsSpeaker { Image(systemName: "speaker.wave.2.fill").imageScale(.small) }
  }

  /// `MomentLine` reads its three subviews by position, so the speaker's place is held when there is no sound.
  @ViewBuilder private var momentSpeaker: some View {
    if showsSpeaker { speaker } else { Color.clear.frame(width: 0, height: 0) }
  }

  /// Nothing at all when there is nothing to say, so the name keeps no gap beside it.
  @ViewBuilder private func accessories(_ label: String?) -> some View {
    if showsSpeaker || isLiveNow || tile.isReconnecting {
      HStack(spacing: 12) {
        speaker
        if tile.isReconnecting { Text(TileWords.reconnecting).typeStyle(.caption) }
        if isLiveNow, tile.behind == nil { LiveBadge() }
        if let words = label ?? (isLiveNow ? tile.behind : nil) { Text(words).typeStyle(.caption) }
      }
    }
  }
}

/// Lays out a name, a speaker and an event on one line, and gives the event a width of zero where the rule says it leaves.
private struct MomentLine: Layout {
  let largestText: Bool

  private let gap: CGFloat = 20

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
    let widths = widths(of: sizes, room: proposal.width ?? .infinity)
    return CGSize(width: widths.reduce(0, +) + gap * Double(widths.count { $0 > 0 } - 1), height: sizes.map(\.height).max() ?? 0)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
    var x = bounds.minX
    for (index, width) in widths(of: sizes, room: proposal.width ?? bounds.width).enumerated() {
      subviews[index].place(
        at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: width, height: bounds.height)
      )
      x += width + (width > 0 || index == 0 ? gap : 0)
    }
  }

  private func widths(of sizes: [CGSize], room: CGFloat) -> [CGFloat] {
    let speaker = sizes[1].width > 0 ? sizes[1].width + gap : 0
    let fit = TogetherRules.momentFit(
      name: sizes[0].width, event: sizes[2].width, room: room - speaker, gap: gap, largestText: largestText
    )
    return switch fit {
    case .whole: sizes.map(\.width)
    case let .cutName(width): [width, sizes[1].width, sizes[2].width]
    case .nameOnly: [min(sizes[0].width, room - speaker), sizes[1].width, 0]
    }
  }
}
