import AdAstraCore
import SwiftUI

struct ShortVersionOverlay: View {
  let state: ShortVersionState
  private let assistive = AssistiveState.shared

  var body: some View {
    ZStack(alignment: .topTrailing) {
      Color.black
        .opacity(state.isBlack ? 1 : 0)
        .ignoresSafeArea()
        .animation(.linear(duration: ReelPlayer.fadeSeconds), value: state.isBlack)
        .accessibilityHidden(true)
      PartName(text: state.name, hint: state.hint)
        .animation(.easeOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 0.25), value: state.name)
    }
    .assistiveSettings()
  }
}
