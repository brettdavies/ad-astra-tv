import SwiftUI

struct MissionButtons: View {
  let row: [MissionButton]
  let hasPlace: Bool
  let shortVersion: ShortVersionCard?
  let modes: [JoinableMode]
  let focus: FocusState<MissionButton?>.Binding
  let press: (MissionButton) -> Void
  let join: (JoinableMode) -> Void

  var body: some View {
    WrappedRow(spacing: GlassMetrics.buttonSpacing) {
      ForEach(row, id: \.self) { button in
        control(button)
          .buttonStyle(.capsuleGlass)
          .focused(focus, equals: button)
          .accessibilityLabel(button == .shortVersion ? shortVersion?.spoken ?? "" : title(of: button))
          .accessibilityIdentifier("mission-\(button)")
      }
    }
  }

  @ViewBuilder private func control(_ button: MissionButton) -> some View {
    if button == .multiview, !modes.isEmpty {
      Menu(MultiviewButton.title) {
        Button(MultiviewButton.addTitle, systemImage: MultiviewButton.addIcon) { press(button) }
        ForEach(modes, id: \.self) { mode in
          Button(mode.title, image: ImageResource(name: mode.icon, bundle: .main)) { join(mode) }
        }
      }
    } else {
      Button(title(of: button)) { press(button) }
    }
  }

  private func title(of button: MissionButton) -> String {
    switch button {
    case .first: hasPlace ? "Resume" : "Watch"
    case .fromStart: InfoActions.title(for: .fromStart)
    case .shortVersion: shortVersion?.offer ?? ""
    case .multiview: MultiviewButton.title
    }
  }
}
