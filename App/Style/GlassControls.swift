import SwiftUI

enum GlassMetrics {
  static let buttonHeight: CGFloat = 66
  static let buttonInset: CGFloat = 32
  static let buttonSpacing: CGFloat = 28
  static let outlineWidth: CGFloat = 2
  static let restShadeOpacity = 0.59

  static func contentWidth(buttonWidth: CGFloat) -> CGFloat {
    buttonWidth - 2 * buttonInset
  }
}

private struct GlassSurface<S: InsettableShape>: ViewModifier {
  let shape: S
  let isFocused: Bool
  private let assistive = AssistiveState.shared

  private var isSolid: Bool { assistive.reduceTransparency || assistive.increaseContrast }

  /// The content stays one view in every state. A button that is replaced as it gains focus is lost to VoiceOver when a
  /// video over the page closes.
  func body(content: Content) -> some View {
    content
      .background(shape.fill(fill))
      .overlay(outline)
      .glassEffect(isFocused || isSolid ? .identity : .regular, in: shape)
  }

  private var fill: Color {
    if isFocused { return Palette.focusWhite }
    return isSolid ? Palette.solidControl : Palette.nearBlack.opacity(GlassMetrics.restShadeOpacity)
  }

  @ViewBuilder private var outline: some View {
    if assistive.increaseContrast, !isFocused {
      shape.strokeBorder(Palette.coolWhite, lineWidth: GlassMetrics.outlineWidth)
    }
  }
}

extension View {
  func glassSurface(in shape: some InsettableShape, isFocused: Bool = false) -> some View {
    modifier(GlassSurface(shape: shape, isFocused: isFocused))
  }
}

struct CapsuleGlassButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    CapsuleGlassBody(label: configuration.label)
      .pressDip(configuration.isPressed)
  }
}

extension ButtonStyle where Self == CapsuleGlassButtonStyle {
  static var capsuleGlass: CapsuleGlassButtonStyle { CapsuleGlassButtonStyle() }
}

private struct CapsuleGlassBody: View {
  let label: ButtonStyleConfiguration.Label
  @Environment(\.isFocused) private var isFocused
  @ScaledMetric(relativeTo: .body) private var height = GlassMetrics.buttonHeight
  private let assistive = AssistiveState.shared

  var body: some View {
    label
      .typeStyle(.body)
      .lineLimit(1)
      .fixedSize(horizontal: true, vertical: false)
      .foregroundStyle(isFocused ? Palette.nearBlack : Palette.coolWhite)
      .padding(.horizontal, GlassMetrics.buttonInset)
      .frame(minHeight: height)
      .glassSurface(in: Capsule(), isFocused: isFocused)
      .scaleEffect(isFocused && !assistive.reduceMotion ? 1.07 : 1)
      .animation(.easeOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 0.22), value: isFocused)
  }
}
