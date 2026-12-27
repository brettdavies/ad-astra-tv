import AdAstraCore
import SwiftUI

struct TroubleNoticeView: View {
  enum Size { case message, hero }

  let notice: TroubleNotice
  var size = Size.message
  var wantsFocus = false
  var isCentered = false
  var onButton: ((TroubleButton) async -> Void)?

  @FocusState private var buttonIsFocused: Bool
  @State private var isBusy = false
  @State private var triedWords: String?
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
        Button(button.title) {
          Task {
            isBusy = button == .tryAgain
            triedWords = notice.afterFailedTry
            await onButton(button)
            isBusy = false
          }
        }
        .buttonStyle(.capsuleGlass)
        .focused($buttonIsFocused)
        .accessibilityIdentifier(button == .tryAgain ? "tryAgain" : "showAll")
        .accessibilityValue(isBusy && button == .tryAgain ? "Loading" : "")
        .overlay(alignment: isCentered ? .bottom : .trailing) {
          ZStack {
            if isBusy, button == .tryAgain {
              ProgressView()
            } else if let words = notice.afterFailedTry, words == triedWords {
              Text(words)
                .typeStyle(.callout)
                .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
                .fixedSize()
                .onAppear { Announcer.post(words) }
            }
          }
          .alignmentGuide(.trailing) { $0[.leading] - GlassMetrics.buttonSpacing }
          .alignmentGuide(.bottom) { $0[.top] - GlassMetrics.buttonSpacing }
        }
        .padding(.top, 20)
      }
    }
    .multilineTextAlignment(isCentered ? .center : .leading)
    .frame(maxWidth: .infinity, alignment: edge)
    .focusSection()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("troubleNotice")
    .onChange(of: notice) { old, new in
      guard old.afterFailedTry != new.afterFailedTry else { return }
      triedWords = isBusy && old.title == new.title ? new.afterFailedTry : nil
    }
    .task(id: wantsFocus) { if wantsFocus { buttonIsFocused = true } }
  }
}

extension AppServices {
  private static let shortestRetrySeconds: Double = 1

  /// A second Try Again while one is running joins it.
  func perform(_ button: TroubleButton) async {
    switch button {
    case .tryAgain:
      if let retry { return await retry.value }
      let task = Task {
        async let shortest: Void? = try? time.sleep(for: Self.shortestRetrySeconds)
        await catalog.refresh()
        _ = await shortest
      }
      retry = task
      await task.value
      retry = nil
    case .showAll: preferences.filters = VideoFilters()
    }
  }
}
