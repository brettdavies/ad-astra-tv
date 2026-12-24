import AdAstraCore
import SwiftUI

struct TroubleNoticeView: View {
  enum Size { case message, hero }

  let notice: TroubleNotice
  var size = Size.message
  var wantsFocus = false
  var isCentered = false
  var onButton: ((TroubleButton) -> Void)?

  @FocusState private var buttonIsFocused: Bool
  private let assistive = AssistiveState.shared

  private var edge: Alignment { isCentered ? .center : .leading }

  var body: some View {
    VStack(alignment: isCentered ? .center : .leading, spacing: 14) {
      Text(notice.title)
        .typeStyle(size == .hero ? .display : .title3)
        .foregroundStyle(Palette.text(.primary, increaseContrast: assistive.increaseContrast))
        .accessibilityAddTraits(.isHeader)
      if let message = notice.message {
        Text(message)
          .typeStyle(.callout)
          .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
          .frame(maxWidth: 900, alignment: edge)
          .fixedSize(horizontal: false, vertical: true)
      }
      if let button = notice.button, let onButton {
        Button(button.title) { onButton(button) }
          .buttonStyle(.capsuleGlass)
          .focused($buttonIsFocused)
          .accessibilityIdentifier(button == .tryAgain ? "tryAgain" : "showAll")
          .padding(.top, 20)
      }
    }
    .multilineTextAlignment(isCentered ? .center : .leading)
    .frame(maxWidth: .infinity, alignment: edge)
    .focusSection()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("troubleNotice")
    .task(id: wantsFocus) { if wantsFocus { buttonIsFocused = true } }
  }
}

extension AppServices {
  func perform(_ button: TroubleButton) {
    switch button {
    case .tryAgain: Task { await catalog.refresh() }
    case .showAll: preferences.filters = VideoFilters()
    }
  }
}
