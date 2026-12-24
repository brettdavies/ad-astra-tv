import AdAstraCore
import SwiftUI

struct AllVideosHeader: View {
  let page: LaunchPage
  let isDimmed: Bool
  let notice: TroubleNotice?
  @Binding var filters: VideoFilters
  let focus: FocusState<String?>.Binding
  let choose: (LaunchChoice) -> Void
  let onNoticeButton: (TroubleButton) -> Void

  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: GlassMetrics.buttonSpacing) {
        if !isDimmed, !page.choice.isNarrowing { FilterButtons(filters: $filters) }
      }
      .frame(maxWidth: .infinity, minHeight: GlassMetrics.buttonHeight, alignment: .leading)
      .padding(.top, 60)
      .focusSection()
      titleLine
        .padding(.top, 32)
        .padding(.bottom, 34)
      if let notice {
        TroubleNoticeView(notice: notice, wantsFocus: notice.button == .tryAgain, onButton: onNoticeButton)
          .padding(.bottom, 40)
      }
    }
  }

  @ViewBuilder private var titleLine: some View {
    if textSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: 28) {
        title
        menus(alignment: .leading).focusSection()
      }
    } else {
      HStack(spacing: 40) {
        title
        menus(alignment: .trailing)
      }
      .focusSection()
    }
  }

  private var title: some View {
    HStack(alignment: .firstTextBaseline, spacing: 22) {
      Text("All Videos")
        .typeStyle(.title1)
        .foregroundStyle(Palette.coolWhite)
        .accessibilityAddTraits(.isHeader)
      Text(page.countLabel)
        .typeStyle(.body)
        .foregroundStyle(Palette.coolWhite.opacity(TextTone.supporting.opacity))
        .accessibilityIdentifier("launchCount")
    }
  }

  @ViewBuilder private func menus(alignment: Alignment) -> some View {
    if !isDimmed {
      LaunchMenus(page: page, focus: focus, choose: choose)
        .frame(maxWidth: .infinity, alignment: alignment)
    }
  }
}
