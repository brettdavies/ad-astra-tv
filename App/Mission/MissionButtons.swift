import SwiftUI

struct MissionButtons: View {
  let row: [MissionButton]
  let hasPlace: Bool
  let shortVersion: ShortVersionCard?
  let focus: FocusState<MissionButton?>.Binding
  let press: (MissionButton) -> Void

  var body: some View {
    WrappedRow(spacing: GlassMetrics.buttonSpacing) {
      ForEach(row, id: \.self) { button in
        Button(title(of: button)) { press(button) }
          .buttonStyle(.capsuleGlass)
          .focused(focus, equals: button)
          .accessibilityLabel(button == .shortVersion ? shortVersion?.spoken ?? "" : title(of: button))
          .accessibilityIdentifier("mission-\(button)")
      }
    }
  }

  private func title(of button: MissionButton) -> String {
    switch button {
    case .first: hasPlace ? "Resume" : "Watch"
    case .fromStart: InfoActions.title(for: .fromStart)
    case .shortVersion: shortVersion?.offer ?? ""
    }
  }
}
