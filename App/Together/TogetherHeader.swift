import AdAstraCore
import SwiftUI

struct TogetherHeader: View {
  let page: LaunchPage
  let isDimmed: Bool
  let notice: TroubleNotice?
  let focus: FocusState<String?>.Binding
  let choose: (LaunchChoice) -> Void
  let chooseKind: (LandingKind) -> Void
  let onNoticeButton: (TroubleButton) async -> Void
  private let assistive = AssistiveState.shared

  var body: some View {
    VStack(alignment: .leading, spacing: TogetherLayout.menusGap) {
      HStack(alignment: .firstTextBaseline, spacing: 22) {
        Text(page.kind == nil ? "Launch Together" : "Land Together")
          .typeStyle(.title1)
          .foregroundStyle(Palette.coolWhite)
          .accessibilityAddTraits(.isHeader)
        Text(page.countLabel)
          .typeStyle(.body)
          .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
          .accessibilityIdentifier("launchCount")
      }
      if !isDimmed {
        LaunchMenus(page: page, focus: focus, choose: choose, chooseKind: chooseKind)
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
}
