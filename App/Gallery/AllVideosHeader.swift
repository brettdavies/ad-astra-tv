import AdAstraCore
import SwiftUI

struct AllVideosHeader: View {
  /// Small enough that a still in focus in the second row shows its date with the page at its top.
  private static let lineGap: CGFloat = 14

  let page: LaunchPage
  let described: Video?
  let isUnderNotice: Bool
  let isDimmed: Bool
  let notice: TroubleNotice?
  let focus: FocusState<String?>.Binding
  let choose: (LaunchChoice) -> Void
  let chooseVideos: (VideoFilters) -> Void
  let onNoticeButton: (TroubleButton) async -> Void
  let onSearch: () -> Void
  let onRightOfSearch: () -> Void

  @Environment(\.dynamicTypeSize) private var textSize
  private let assistive = AssistiveState.shared
  private var isLarge: Bool { textSize.isAccessibilitySize }

  var body: some View {
    // Focus scrolls the page unless a still ends 180 points above the bottom edge, so large text gets smaller gaps.
    VStack(alignment: .leading, spacing: isLarge ? 12 : TogetherLayout.menusGap) {
      titleLine.zIndex(1)
      if !isDimmed {
        LaunchMenus(
          page: page, focus: focus, choose: choose, chooseVideos: chooseVideos, onSearch: onSearch,
          onRightOfSearch: onRightOfSearch
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusSection()
      }
      if let notice {
        TroubleNoticeView(notice: notice, wantsFocus: notice.button == .tryAgain, onButton: onNoticeButton)
      }
      if !isDimmed, !isLarge { videoLine.padding(.top, Self.lineGap - TogetherLayout.menusGap) }
    }
    .padding(.top, isLarge ? 24 : TogetherLayout.titleTop)
    .padding(.bottom, isLarge ? 12 : isDimmed ? 40 : 6)
  }

  @ViewBuilder private var titleLine: some View {
    if isLarge {
      VStack(alignment: .leading, spacing: 0) {
        title
        ZStack(alignment: .topLeading) {
          count.opacity(described == nil ? 1 : 0)
          if !isDimmed { videoLine }
        }
      }
    } else {
      HStack(alignment: .firstTextBaseline, spacing: 22) {
        title
        count
      }
    }
  }

  private var videoLine: some View {
    FocusedVideoLine(video: described, isUnderNotice: isUnderNotice, largeTextLines: 2)
  }

  private var title: some View {
    Text("Browse Videos")
      .typeStyle(.title1)
      .foregroundStyle(Palette.coolWhite)
      .accessibilityAddTraits(.isHeader)
      .accessibilityValue(isLarge && described != nil ? page.countLine : "")
      .accessibilityIdentifier("allVideosTitle")
  }

  private var count: some View {
    Text(page.countLine)
      .typeStyle(.body)
      .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityIdentifier("launchCount")
  }
}
