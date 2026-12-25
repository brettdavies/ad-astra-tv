import AdAstraCore
import SwiftUI

struct AllVideosHeader: View {
  let page: LaunchPage
  let isDimmed: Bool
  let notice: TroubleNotice?
  let focus: FocusState<String?>.Binding
  let choose: (LaunchChoice) -> Void
  let onNoticeButton: (TroubleButton) -> Void
  let onSearch: () -> Void

  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    VStack(alignment: .leading, spacing: TogetherLayout.menusGap) {
      titleLine
      if !isDimmed {
        LaunchMenus(page: page, focus: focus, choose: choose, onSearch: onSearch)
          .frame(maxWidth: .infinity, alignment: .leading)
          .focusSection()
      }
      if let notice {
        TroubleNoticeView(notice: notice, wantsFocus: notice.button == .tryAgain, onButton: onNoticeButton)
      }
    }
    .padding(.top, TogetherLayout.titleTop)
    .padding(.bottom, 40)
  }

  @ViewBuilder private var titleLine: some View {
    if textSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: 8) {
        title
        count
      }
    } else {
      HStack(alignment: .firstTextBaseline, spacing: 22) {
        title
        count
      }
    }
  }

  private var title: some View {
    Text("All Videos")
      .typeStyle(.title1)
      .foregroundStyle(Palette.coolWhite)
      .accessibilityAddTraits(.isHeader)
      .accessibilityIdentifier("allVideosTitle")
  }

  private var count: some View {
    Text(page.countLine)
      .typeStyle(.body)
      .foregroundStyle(Palette.coolWhite.opacity(TextTone.supporting.opacity))
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityIdentifier("launchCount")
  }
}
