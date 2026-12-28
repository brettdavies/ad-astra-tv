import Observation
import SwiftUI

@MainActor @Observable
final class OfferTitleState {
  var title = ""
  var showsLiveBadge = false
  var buttonCount = 2
  var isVisible = false
}

struct OfferTitle: View {
  let state: OfferTitleState
  private let assistive = AssistiveState.shared

  var body: some View {
    ZStack(alignment: .bottomTrailing) {
      Color.clear
      if state.isVisible {
        OfferShade(buttonCount: state.buttonCount)
          .transition(.opacity)
        FittedTitle(state.title, limit: 820) {
          if state.showsLiveBadge { LiveBadge() }
        }
        .foregroundStyle(Palette.coolWhite)
        .padding(.horizontal, 32)
        .padding(.vertical, 14)
        .glassSurface(in: Capsule())
        // Stands on the system offer buttons, whose place is fixed. The safe area still holds Apple's bar as it fades.
        .padding(.trailing, 96)
        .padding(.bottom, 260)
        .transition(.opacity)
      }
    }
    .ignoresSafeArea()
    .animation(.easeOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 0.25), value: state.isVisible)
    .accessibilityHidden(true)
  }
}
