import AdAstraCore
import SwiftUI

struct PartName: View {
  private static let spacing: CGFloat = 12

  let text: String?
  let hint: String?
  private let assistive = AssistiveState.shared

  var body: some View {
    VStack(alignment: .trailing, spacing: Self.spacing) {
      line("Liftoff in 4:10").hidden()
      if let text {
        line(text)
          .foregroundStyle(Palette.text(.primary, increaseContrast: assistive.increaseContrast))
          .glassSurface(in: Capsule())
          .transition(.opacity)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(LaunchWords.spoken(text))
          .accessibilityIdentifier("partName")
        if let hint {
          line(hint)
            .foregroundStyle(Palette.text(.primary, increaseContrast: assistive.increaseContrast))
            .glassSurface(in: Capsule())
            .transition(.opacity)
            .accessibilityIdentifier("partsHint")
        }
      }
    }
    .padding(.top, HeadsUpPlacement.top)
    .padding(.trailing, HeadsUpPlacement.trailing)
  }

  private func line(_ words: String) -> some View {
    Text(words)
      .typeStyle(.callout)
      .lineLimit(1)
      .padding(.horizontal, 28)
      .padding(.vertical, 10)
  }
}
