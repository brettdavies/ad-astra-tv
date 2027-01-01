import SwiftUI

struct StillRowButtonStyle: ButtonStyle {
  let stillWidth: CGFloat

  func makeBody(configuration: Configuration) -> some View {
    StillRowButtonBody(label: configuration.label, stillWidth: stillWidth)
      .pressDip(configuration.isPressed)
  }
}

extension StillRowButtonStyle {
  /// Where a button in focus is drawn, from the place it has in the layout. The still grows about its own middle.
  static func focusedFrame(of layout: CGRect) -> CGRect {
    let grows = AssistiveState.shared.reduceMotion ? 0 : (StillRowButtonBody.lift - 1) / 2
    return layout.insetBy(dx: -grows * layout.width, dy: -grows * layout.width * 9 / 16)
  }
}

private struct StillRowButtonBody: View {
  static let lift: CGFloat = 1.1
  static let cornerRadius: CGFloat = 14

  let label: ButtonStyleConfiguration.Label
  let stillWidth: CGFloat
  @Environment(\.isFocused) private var isFocused
  private let assistive = AssistiveState.shared

  private var stillHeight: CGFloat { (stillWidth * 9 / 16).rounded() }
  private var scale: CGFloat { isFocused && !assistive.reduceMotion ? Self.lift : 1 }

  var body: some View {
    label
      .overlay(alignment: .top) { ring }
      .scaleEffect(scale, anchor: .topLeading)
      .offset(x: (1 - scale) * stillWidth / 2, y: (1 - scale) * stillHeight / 2)
      .animation(.easeOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 0.26), value: isFocused)
  }

  private var ring: some View {
    RoundedRectangle(cornerRadius: Self.cornerRadius)
      .strokeBorder(Palette.focusWhite, lineWidth: assistive.reduceMotion ? 8 : 4)
      .frame(width: stillWidth, height: stillHeight)
      .opacity(isFocused ? 1 : 0)
  }
}
