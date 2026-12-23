import AdAstraCore
import SwiftUI

struct MomentsView: View {
  let state: MomentsState
  let choose: (Moment) -> Void
  @Namespace private var focusScope
  private let assistive = AssistiveState.shared

  var body: some View {
    let size = MomentsLayout.card(for: assistive.textSize)
    ScrollViewReader { proxy in
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: MomentsLayout.spacing) {
          ForEach(state.moments) { moment in
            MomentCard(moment: moment, isWatching: moment.id == state.watchingID, size: size) { choose(moment) }
              .id(moment.id)
              .prefersDefaultFocus(moment.id == state.focusID, in: focusScope)
          }
        }
        .padding(.horizontal, MomentsLayout.inset.width)
        .padding(.vertical, MomentsLayout.inset.height)
      }
      .focusScope(focusScope)
      .onAppear { scroll(proxy) }
      .onChange(of: state.moments.isEmpty) { scroll(proxy) }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .assistiveSettings()
  }

  private func scroll(_ proxy: ScrollViewProxy) {
    guard let focusID = state.focusID else { return }
    proxy.scrollTo(focusID, anchor: .center)
  }
}

private struct MomentCard: View {
  let moment: Moment
  let isWatching: Bool
  let size: CGSize
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: 6) {
        Text(moment.title)
          .typeStyle(.callout)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
        Spacer(minLength: 0)
        Text(isWatching ? "\(moment.clockText), watching" : moment.clockText)
          .typeStyle(.captionSmall)
          .lineLimit(1)
      }
      .frame(width: size.width - 2 * 24, height: size.height - 2 * 24, alignment: .topLeading)
      .padding(24)
    }
    .buttonStyle(MomentCardStyle())
    .accessibilityLabel(moment.spokenLabel(isWatching: isWatching))
    .accessibilityIdentifier("moment-\(moment.id)")
  }
}

private struct MomentCardStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    MomentCardBody(label: configuration.label)
  }
}

private struct MomentCardBody: View {
  let label: ButtonStyleConfiguration.Label
  @Environment(\.isFocused) private var isFocused
  private let assistive = AssistiveState.shared

  var body: some View {
    label
      .foregroundStyle(isFocused ? Palette.nearBlack : Palette.text(.primary, increaseContrast: assistive.increaseContrast))
      .glassSurface(in: RoundedRectangle(cornerRadius: 28), isFocused: isFocused)
      .scaleEffect(isFocused && !assistive.reduceMotion ? 1.07 : 1)
      .animation(.easeOut(duration: assistive.reduceMotion ? 0.12 : 0.22), value: isFocused)
  }
}
