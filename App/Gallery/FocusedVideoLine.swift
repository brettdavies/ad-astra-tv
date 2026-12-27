import AdAstraCore
import SwiftUI

/// One line about the video in focus. It keeps its height with nothing to say, and stays at the top of the screen when
/// the list scrolls under it.
struct FocusedVideoLine: View {
  let video: Video?
  var isUnderNotice = false

  @Environment(\.dynamicTypeSize) private var textSize
  @State private var isPinned = false
  private let assistive = AssistiveState.shared

  private func words(length: (Video) -> String?) -> [String] {
    guard let video else { return [] }
    return [length(video), video.description].compactMap(\.self).filter { !$0.isEmpty }
  }

  private var noticeRoom: CGFloat {
    guard isUnderNotice else { return 0 }
    return (textSize.isAccessibilitySize ? LiveNotice.largestTextWidth : LiveNotice.width) + 40
  }

  /// At the largest text the page can rest a little below its top, with the menus right under the line.
  private var pinnedTop: CGFloat { textSize.isAccessibilitySize ? 48 : 60 }
  private var gapBelow: CGFloat { textSize.isAccessibilitySize ? 8 : 20 }

  var body: some View {
    let words = words(length: GalleryRules.length)
    let top = pinnedTop
    ZStack(alignment: .leading) {
      Text(" ").accessibilityHidden(true)
      HStack(spacing: 36) {
        ForEach(words, id: \.self) { word in
          Text(word).layoutPriority(word == words.first ? 1 : 0)
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(self.words(length: GalleryRules.spokenLength).joined(separator: ", "))
      .accessibilityIdentifier("focusedVideoLine")
      .accessibilityHidden(words.isEmpty)
    }
    .typeStyle(.captionSmall)
    .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
    .lineLimit(1)
    .padding(.trailing, noticeRoom)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background {
      Palette.nearBlack
        .opacity(isPinned ? 1 : 0)
        .padding(.top, -top)
        .padding(.bottom, -gapBelow)
        .padding(.horizontal, -StillRow.margin)
    }
    .visualEffect { content, proxy in
      content.offset(y: max(0, top - proxy.frame(in: .global).minY))
    }
    .onGeometryChange(for: Bool.self) { $0.frame(in: .global).minY < top } action: { isPinned = $0 }
  }
}
