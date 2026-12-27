import AdAstraCore
import Observation
import SwiftUI

@MainActor @Observable
final class HeadsUpState {
  /// The name of a part that has just started takes the label's place while it shows.
  var part: ShortVersionState?
  private var label: String?

  var text: String? { part?.name == nil ? label : nil }

  func show(_ label: String?) {
    if label != self.label { self.label = label }
  }
}

enum HeadsUpPlacement {
  static let top: CGFloat = 30
  static let trailing: CGFloat = 30
}

struct HeadsUpCapsule: View {
  let state: HeadsUpState
  private let assistive = AssistiveState.shared

  var body: some View {
    ZStack(alignment: .topTrailing) {
      Color.clear
      if let text = state.text {
        Text(text)
          .typeStyle(.callout)
          .lineLimit(1)
          .foregroundStyle(Palette.text(.primary, increaseContrast: assistive.increaseContrast))
          .padding(.horizontal, 28)
          .padding(.vertical, 10)
          .glassSurface(in: Capsule())
          .padding(.top, HeadsUpPlacement.top)
          .padding(.trailing, HeadsUpPlacement.trailing)
          .transition(.opacity)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(LaunchWords.spoken(text))
          .accessibilityIdentifier("headsUp")
      }
    }
    .animation(.easeOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 0.25), value: state.text)
    .assistiveSettings()
  }
}
