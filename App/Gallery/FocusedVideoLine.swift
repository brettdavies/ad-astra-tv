import AdAstraCore
import SwiftUI

/// Two lines about the video in focus, or `largeTextLines` at the largest text. It keeps its height with nothing to say,
/// and stays at the top of the screen when the list scrolls under it.
struct FocusedVideoLine: View {
  let video: Video?
  var isUnderNotice = false
  var largeTextLines = 1

  @Environment(\.dynamicTypeSize) private var textSize
  @State private var isPinned = false
  private let assistive = AssistiveState.shared

  private func words(length: (Video) -> String?) -> [String] {
    guard let video else { return [] }
    return [length(video), video.description].compactMap(\.self).filter { !$0.isEmpty }
  }

  private var noticeRoom: CGFloat {
    guard isUnderNotice else { return 0 }
    return (textSize.isAccessibilitySize ? WatchLiveNotice.largestTextWidth : WatchLiveNotice.width) + 40
  }

  /// At the largest text the page can rest a little below its top, with the menus right under the line.
  private var pinnedTop: CGFloat { textSize.isAccessibilitySize ? (lines > 1 ? 44 : 48) : 60 }
  private var gapBelow: CGFloat { textSize.isAccessibilitySize ? (lines > 1 ? 0 : 8) : 20 }

  private var lines: Int { textSize.isAccessibilitySize ? largeTextLines : 2 }

  var body: some View {
    let words = words(length: GalleryRules.length)
    let top = pinnedTop
    ZStack(alignment: .topLeading) {
      // `reservesSpace` leaves out the space between lines, so real lines hold the place.
      Text(Array(repeating: " ", count: lines).joined(separator: "\n")).accessibilityHidden(true)
      HStack(alignment: .firstTextBaseline, spacing: 36) {
        ForEach(words, id: \.self) { word in
          Text(word).lineLimit(lines).layoutPriority(word == words.first ? 1 : 0)
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(self.words(length: GalleryRules.spokenLength).joined(separator: ", "))
      .accessibilityIdentifier("focusedVideoLine")
      .accessibilityHidden(words.isEmpty)
    }
    .typeStyle(.captionSmall)
    .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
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
