import AdAstraCore
import SwiftUI

struct RestingClock: View {
  static let spots: [CGPoint] = [
    CGPoint(x: 80, y: 640), CGPoint(x: 940, y: 640), CGPoint(x: 940, y: 120), CGPoint(x: 80, y: 120),
  ]
  static let width: CGFloat = 820

  let title: String
  let words: CountdownWords
  let liveLine: String?
  let spot: Int
  let onWake: () -> Void
  let onLeave: () -> Void

  @FocusState private var isFocused: Bool
  private let assistive = AssistiveState.shared

  var body: some View {
    let point = Self.spots[spot % Self.spots.count]
    Button(action: onWake) {
      content
        .frame(width: Self.width, alignment: .leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.leading, point.x)
        .padding(.top, point.y)
        .id(spot)
        .transition(.opacity)
    }
    .buttonStyle(RestingButtonStyle())
    .focused($isFocused)
    .onMoveCommand { _ in onWake() }
    .onPlayPauseCommand(perform: onWake)
    .onExitCommand(perform: onLeave)
    .onAppear { isFocused = true }
    .animation(.easeInOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 0.65), value: spot)
    .ignoresSafeArea()
    .accessibilityIdentifier("countdownRest")
  }

  private var content: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(title)
        .typeStyle(.headline)
        .lineLimit(2)
        .foregroundStyle(Palette.text(.unheard, increaseContrast: assistive.increaseContrast))
        .accessibilityIdentifier("countdownName")
      CountdownClock(words: words, isResting: true)
      if let liveLine {
        Text(liveLine)
          .typeStyle(.callout)
          .foregroundStyle(Palette.text(.unheard, increaseContrast: assistive.increaseContrast))
          .padding(.top, 8)
          .accessibilityIdentifier("countdownLiveLine")
      }
    }
  }
}

private struct RestingButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
  }
}
